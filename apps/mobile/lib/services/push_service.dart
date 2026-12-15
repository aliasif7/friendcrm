import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

typedef DeviceRegistrar = Future<void> Function(String token, String platform);
typedef DeviceUnregistrar = Future<void> Function(String token);
typedef ContactDeepLinkHandler = void Function(String contactId);
typedef GroupDeepLinkHandler = void Function(String groupId);

/// Shown when iOS notification permission is granted but APNs never arrives.
const String kApnsTokenMissingMessage =
    'iOS push is not ready yet — the APNs device token is still missing. '
    'Confirm Push Notifications is enabled for this App ID, that the app was '
    'built with the Push capability, then restart the app and try again.';

/// True when [error] is the Firebase "APNS token has not been set yet" failure.
bool isApnsTokenMissingError(Object error) {
  if (error is FirebaseException) {
    if (error.code == 'apns-token-not-set') return true;
    final message = error.message ?? '';
    if (message.contains('APNS token has not been set') ||
        message.contains('apns-token-not-set')) {
      return true;
    }
  }
  final text = error.toString();
  return text.contains('apns-token-not-set') ||
      text.contains('APNS token has not been set');
}

/// Polls until an APNs token appears, or returns null after [attempts].
///
/// On a real device APNs often lands a short time after notification permission
/// is granted. Calling FCM [getToken] before that throws
/// `firebase_messaging/apns-token-not-set`.
Future<String?> waitForApnsToken({
  required Future<String?> Function() getApnsToken,
  int attempts = 10,
  Duration delay = const Duration(milliseconds: 400),
}) async {
  for (var i = 0; i < attempts; i++) {
    final token = await getApnsToken();
    if (token != null && token.isNotEmpty) {
      return token;
    }
    if (i < attempts - 1) {
      await Future<void>.delayed(delay);
    }
  }
  return null;
}

/// Registers for FCM when Firebase is configured; otherwise no-ops gracefully.
class PushService extends ChangeNotifier {
  PushService({
    required this.registerDevice,
    required this.unregisterDevice,
  });

  final DeviceRegistrar registerDevice;
  final DeviceUnregistrar unregisterDevice;
  ContactDeepLinkHandler? onOpenContact;
  GroupDeepLinkHandler? onOpenGroup;

  bool _firebaseReady = false;
  bool permissionAsked = false;
  bool permissionGranted = false;
  String? lastToken;

  /// Human-readable reason the last register / unregister attempt failed.
  /// Prefer this over raw Firebase exception text in the UI.
  String? lastError;

  Future<void> init() async {
    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
    } catch (e) {
      debugPrint(
        'Firebase not configured (expected until google-services / GoogleService-Info added): $e',
      );
      _firebaseReady = false;
      return;
    }

    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessage);
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      _handleMessage(initial);
    }

    FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      lastToken = token;
      await _upsert(token);
      notifyListeners();
    });
  }

  void _handleMessage(RemoteMessage message) {
    final groupId = message.data['groupId'];
    if (groupId is String && groupId.isNotEmpty) {
      onOpenGroup?.call(groupId);
      return;
    }
    final contactId = message.data['contactId'];
    if (contactId is String && contactId.isNotEmpty) {
      onOpenContact?.call(contactId);
    }
  }

  Future<bool> requestPermissionAndRegister() async {
    permissionAsked = true;
    lastError = null;
    if (!_firebaseReady) {
      permissionGranted = false;
      lastError =
          'Reminders are not available yet — Firebase is not configured on this build.';
      notifyListeners();
      return false;
    }

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    permissionGranted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;

    if (!permissionGranted) {
      lastError =
          'Notification permission was not granted. Turn on notifications for Ember in iOS Settings, then try again.';
      notifyListeners();
      return false;
    }

    final token = await _fetchFcmToken();
    if (token == null) {
      notifyListeners();
      return false;
    }
    lastToken = token;
    lastError = null;
    await _upsert(token);
    notifyListeners();
    return true;
  }

  /// Stops gentle reminders on this device: drops the server token and FCM token.
  /// Does not revoke OS notification permission (user can change that in Settings).
  Future<bool> unregister() async {
    lastError = null;
    final token = lastToken;
    if (token != null) {
      try {
        await unregisterDevice(token);
      } catch (e) {
        lastError = 'Could not remove this device from gentle reminders.';
        debugPrint('PushService: unregisterDevice failed: $e');
        notifyListeners();
        return false;
      }
    }

    if (_firebaseReady) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (e) {
        debugPrint('PushService: deleteToken failed: $e');
      }
    }

    lastToken = null;
    permissionGranted = false;
    lastError = null;
    notifyListeners();
    return true;
  }

  Future<void> _upsert(String token) async {
    final platform = Platform.isIOS ? 'ios' : 'android';
    await registerDevice(token, platform);
  }

  /// TEMPORARY: used by the Settings test-reminder control.
  /// Returns an error when permission is off or this device has no push token.
  Future<({String? error, String? token})> inspectTestReminderTarget() async {
    lastError = null;
    if (!_firebaseReady) {
      lastError =
          'This device has no push token because Firebase is not configured.';
      return (error: lastError, token: null);
    }

    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    final allowed =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
    permissionAsked = true;
    permissionGranted = allowed;
    if (!allowed) {
      lastError =
          'Notification permission is off. Turn on gentle reminders, then try again.';
      notifyListeners();
      return (error: lastError, token: null);
    }

    var token = lastToken;
    token ??= await _fetchFcmToken();
    notifyListeners();
    if (token == null || token.isEmpty) {
      return (
        error: lastError ??
            'This device has no push token. Turn on gentle reminders, then try again.',
        token: null,
      );
    }
    lastToken = token;
    lastError = null;
    return (error: null, token: token);
  }

  /// Waits for the iOS APNs token when needed, then requests an FCM token.
  /// Sets [lastError] to a clear human message on failure; never leaves the
  /// raw Firebase APNs exception as the primary copy.
  Future<String?> _fetchFcmToken() async {
    if (Platform.isIOS) {
      final apns = await waitForApnsToken(
        getApnsToken: () => FirebaseMessaging.instance.getAPNSToken(),
      );
      if (apns == null) {
        lastError = kApnsTokenMissingMessage;
        debugPrint(
          'PushService: APNs token still missing after retries; skipping getToken.',
        );
        return null;
      }
    }

    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e, st) {
      if (isApnsTokenMissingError(e)) {
        lastError = kApnsTokenMissingMessage;
        debugPrint('PushService: getToken failed — APNs still missing: $e');
        return null;
      }
      lastError =
          'Could not register for push notifications. Restart the app and try again.';
      debugPrint('PushService: getToken failed: $e\n$st');
      return null;
    }
  }
}
