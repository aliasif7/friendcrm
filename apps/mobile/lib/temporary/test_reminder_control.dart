import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../services/push_service.dart';
import '../state/auth_state.dart';

String _humanizePushError(Object error) {
  if (isApnsTokenMissingError(error)) {
    return kApnsTokenMissingMessage;
  }
  return 'Could not schedule the test reminder. Restart the app and try again.';
}

/// TEMPORARY Settings control for checking push delivery.
///
/// Remove this file and the `TestReminderControl` insertion in Settings when
/// device push testing is done. It does not change reminder cadence.
class TestReminderControl extends StatefulWidget {
  const TestReminderControl({super.key});

  @override
  State<TestReminderControl> createState() => _TestReminderControlState();
}

class _TestReminderControlState extends State<TestReminderControl> {
  bool _busy = false;
  bool _isError = false;
  String? _status;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _isError = false;
      _status = null;
    });

    final push = context.read<PushService>();
    final auth = context.read<AuthState>();

    try {
      final block = await push.inspectTestReminderTarget();
      if (block.error != null || block.token == null) {
        _show(block.error ?? 'This device has no push token.', error: true);
        return;
      }

      final platform = Platform.isIOS ? 'ios' : 'android';
      await auth.registerDevice(block.token!, platform);

      // Lets the test banner appear if the app stays in the foreground on iOS.
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final json = await auth.client.request(
        'POST',
        '/me/test-reminder',
        body: {'token': block.token},
      );

      final mode = json['pushMode'] as String?;
      final message = json['message'] as String? ??
          'Test reminder scheduled. It should arrive in about 30 seconds.';
      if (mode == 'stubbed') {
        _show(
          '$message The server is stubbing push, so the notification may not arrive until Firebase is configured.',
          error: true,
        );
        return;
      }
      _show(message, error: false);
    } on ApiException catch (e) {
      _show(e.message, error: true);
    } catch (e) {
      // Prefer a clear human message over raw Firebase exception text.
      _show(_humanizePushError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message, {required bool error}) {
    if (!mounted) return;
    setState(() {
      _isError = error;
      _status = message;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Temporary push test',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Sends one test notification to this device about 30 seconds after you tap.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _send,
            child: Text(
              _busy ? 'Scheduling test…' : 'Send a test reminder in 30 seconds',
            ),
          ),
          if (_status != null) ...[
            const SizedBox(height: 8),
            Text(
              _status!,
              style: TextStyle(color: _isError ? scheme.error : scheme.onSurface),
            ),
          ],
        ],
      ),
    );
  }
}
