import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Result of trying to open the system Messages composer.
enum SmsLaunchOutcome {
  /// Native Messages app opened with the number and body.
  opened,

  /// No usable phone number; body was copied to the clipboard instead.
  copiedNoPhone,

  /// Could not open Messages (and copy was not used).
  failed,
}

class SmsLaunchResult {
  const SmsLaunchResult(this.outcome, {this.detail});

  final SmsLaunchOutcome outcome;
  final String? detail;
}

/// Digits (and leading +) only, for sms: URIs.
String? sanitizePhoneForSms(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final buf = StringBuffer();
  for (var i = 0; i < trimmed.length; i++) {
    final ch = trimmed[i];
    if (ch == '+' && buf.isEmpty) {
      buf.write(ch);
    } else if (ch.compareTo('0') >= 0 && ch.compareTo('9') <= 0) {
      buf.write(ch);
    }
  }
  final out = buf.toString();
  if (out.isEmpty || out == '+') return null;
  return out;
}

/// Builds an `sms:` URI. Uses `?body=` which modern iOS and Android accept.
///
/// Spaces are encoded as `%20`. Dart's [Uri.queryParameters] uses `+`, and
/// Messages shows those plus signs instead of spaces.
Uri buildSmsUri({required String phone, required String body}) {
  return Uri(
    scheme: 'sms',
    path: phone,
    query: 'body=${Uri.encodeComponent(body)}',
  );
}

/// Opens the system Messages composer, or copies the body when there is no phone.
///
/// Does not send through a custom gateway. The user finishes send in Messages.
Future<SmsLaunchResult> openSmsComposer({
  required String? phone,
  required String body,
  Future<bool> Function(Uri uri, {LaunchMode mode})? launch,
  Future<void> Function(ClipboardData data)? setClipboard,
}) async {
  final cleaned = sanitizePhoneForSms(phone);
  final text = body.trim();
  if (cleaned == null) {
    final copy = setClipboard ?? Clipboard.setData;
    await copy(ClipboardData(text: text));
    return const SmsLaunchResult(
      SmsLaunchOutcome.copiedNoPhone,
      detail: 'No phone on file, so the text is on your clipboard.',
    );
  }

  final uri = buildSmsUri(phone: cleaned, body: text);
  final doLaunch = launch ?? launchUrl;
  try {
    final ok = await doLaunch(uri, mode: LaunchMode.externalApplication);
    if (ok) {
      return const SmsLaunchResult(SmsLaunchOutcome.opened);
    }
  } catch (_) {
    // Fall through to failed.
  }
  return const SmsLaunchResult(
    SmsLaunchOutcome.failed,
    detail: 'Could not open Messages just now.',
  );
}
