import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

typedef DeviceRegistrar = Future<void> Function(String token, String platform);
typedef ContactDeepLinkHandler = void Function(String contactId);

/// Registers for FCM when Firebase is configured; otherwise no-ops gracefully.
class PushService extends ChangeNotifier {
  PushService({
    required this.registerDevice,
  });

  final DeviceRegistrar registerDevice;
  ContactDeepLinkHandler? onOpenContact;

  bool _firebaseReady = false;
  bool permissionAsked = false;
  bool permissionGranted = false;
  String? lastToken;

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
    final contactId = message.data['contactId'];
    if (contactId is String && contactId.isNotEmpty) {
      onOpenContact?.call(contactId);
    }
  }

  Future<bool> requestPermissionAndRegister() async {
    permissionAsked = true;
    if (!_firebaseReady) {
      permissionGranted = false;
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
      notifyListeners();
      return false;
    }

    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) {
      notifyListeners();
      return false;
    }
    lastToken = token;
    await _upsert(token);
    notifyListeners();
    return true;
  }

  Future<void> _upsert(String token) async {
    final platform = Platform.isIOS ? 'ios' : 'android';
    await registerDevice(token, platform);
  }
}
