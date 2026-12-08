import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// API origin + build flavor helpers.
///
/// Override at build/run time (preferred for devices + TestFlight):
/// ```bash
/// flutter run --dart-define-from-file=config/dev.json
/// flutter build ipa --dart-define-from-file=config/release.json
/// ```
///
/// Or: `--dart-define=API_BASE_URL=https://… --dart-define=APP_ENV=release`
///
/// **Physical devices / TestFlight cannot reach `localhost` or `10.0.2.2`.**
/// Point `API_BASE_URL` at a public HTTPS host (see `docs/api-hosting.md`).
class ApiConfig {
  ApiConfig._();

  static const String _fromEnv = String.fromEnvironment('API_BASE_URL');

  /// `dev` | `staging` | `release` (informational; set via dart-define).
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  /// Placeholder used when a release/staging build forgot `API_BASE_URL`.
  /// Intentionally invalid so the app still launches for UI review while
  /// network calls fail loudly.
  static const String unsetReleasePlaceholder =
      'https://api.friendcrm.invalid';

  static bool get isReleaseLike =>
      kReleaseMode || appEnv == 'release' || appEnv == 'staging';

  static bool get hasExplicitBaseUrl => _fromEnv.isNotEmpty;

  /// Resolved API origin (no trailing slash).
  static String get apiBaseUrl {
    if (_fromEnv.isNotEmpty) {
      return _stripTrailingSlash(_fromEnv);
    }

    if (isReleaseLike) {
      debugPrint(
        'ApiConfig: API_BASE_URL unset for APP_ENV=$appEnv. '
        'localhost / 10.0.2.2 will not work on a real device or TestFlight. '
        'Rebuild with --dart-define-from-file=config/release.json '
        '(see docs/testflight.md). Using $unsetReleasePlaceholder.',
      );
      return unsetReleasePlaceholder;
    }

    // Debug defaults: Android emulator → host loopback; iOS sim / desktop → localhost.
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  static String get v1 => '$apiBaseUrl/v1';

  static String _stripTrailingSlash(String url) {
    if (url.length > 1 && url.endsWith('/')) {
      return url.substring(0, url.length - 1);
    }
    return url;
  }
}
