import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../services/push_service.dart';
import '../state/auth_state.dart';
import '../theme/ember_theme.dart';

String _humanizePushError(Object error) {
  if (isApnsTokenMissingError(error)) {
    return kApnsTokenMissingMessage;
  }
  return 'Could not schedule the test reminder. Restart the app and try again.';
}

/// TEMPORARY: remaining whole seconds until [sendAt], never negative.
///
/// Uses ceil so the first visible second matches the scheduled delay.
@visibleForTesting
int testReminderSecondsRemaining(DateTime sendAt, DateTime now) {
  final ms = sendAt.difference(now).inMilliseconds;
  if (ms <= 0) return 0;
  return (ms / 1000).ceil();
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
  static const int _defaultDelaySeconds = 30;

  bool _busy = false;
  bool _isError = false;
  String? _status;

  DateTime? _sendAt;
  int? _remainingSeconds;
  Timer? _countdownTick;

  @override
  void dispose() {
    _countdownTick?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    _stopCountdown();
    setState(() {
      _busy = true;
      _isError = false;
      _status = null;
      _sendAt = null;
      _remainingSeconds = null;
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

      final delayRaw = json['delaySeconds'];
      final delaySeconds = delayRaw is int
          ? delayRaw
          : (delayRaw is num ? delayRaw.round() : _defaultDelaySeconds);
      final safeDelay = delaySeconds > 0 ? delaySeconds : _defaultDelaySeconds;

      _show(message, error: false);
      _startCountdown(safeDelay);
    } on ApiException catch (e) {
      _show(e.message, error: true);
    } catch (e) {
      // Prefer a clear human message over raw Firebase exception text.
      _show(_humanizePushError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startCountdown(int delaySeconds) {
    _countdownTick?.cancel();
    final sendAt = DateTime.now().add(Duration(seconds: delaySeconds));
    if (!mounted) return;
    setState(() {
      _sendAt = sendAt;
      _remainingSeconds = testReminderSecondsRemaining(sendAt, DateTime.now());
    });
    _countdownTick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || _sendAt == null) return;
      final remaining = testReminderSecondsRemaining(_sendAt!, DateTime.now());
      setState(() => _remainingSeconds = remaining);
      if (remaining <= 0) {
        _countdownTick?.cancel();
        _countdownTick = null;
      }
    });
  }

  void _stopCountdown() {
    _countdownTick?.cancel();
    _countdownTick = null;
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;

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
          if (_remainingSeconds != null) ...[
            const SizedBox(height: 12),
            _CountdownPanel(
              remainingSeconds: _remainingSeconds!,
              accent: accent,
              dark: dark,
            ),
          ],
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

/// TEMPORARY countdown face. Soft gold Glow on Midnight surface.
class _CountdownPanel extends StatelessWidget {
  const _CountdownPanel({
    required this.remainingSeconds,
    required this.accent,
    required this.dark,
  });

  final int remainingSeconds;
  final Color accent;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final waiting = remainingSeconds > 0;
    final surface = dark ? EmberColors.surfaceRaised : EmberColors.surfaceLight;
    final secondary = dark ? EmberColors.textSecondaryDark : EmberColors.textSecondaryLight;
    final primary = dark ? EmberColors.textPrimaryDark : EmberColors.textPrimaryLight;

    return AnimatedContainer(
      duration: EmberTheme.motion,
      curve: EmberTheme.motionCurve,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: waiting ? 0.45 : 0.18),
          width: waiting ? 1.5 : 1,
        ),
        boxShadow: waiting
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: dark ? 0.45 : 0.22),
                  blurRadius: 16,
                  spreadRadius: 0,
                ),
              ]
            : const [],
      ),
      child: Column(
        children: [
          AnimatedDefaultTextStyle(
            duration: EmberTheme.motion,
            curve: EmberTheme.motionCurve,
            style: TextStyle(
              fontFamily: EmberTheme.headingFamily,
              fontSize: waiting ? 40 : 28,
              fontWeight: FontWeight.w600,
              height: 1.1,
              color: waiting ? accent : secondary,
            ),
            child: Text(
              waiting ? '$remainingSeconds' : '0',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            waiting
                ? (remainingSeconds == 1
                    ? 'second until the test reminder sends'
                    : 'seconds until the test reminder sends')
                : 'Test reminder should have sent',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: waiting ? primary : secondary,
                ),
          ),
        ],
      ),
    );
  }
}
