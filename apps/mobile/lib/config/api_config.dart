class ApiConfig {
  /// Override at build/run time:
  /// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000`
  ///
  /// Defaults:
  /// - Android emulator → host loopback via 10.0.2.2
  /// - iOS simulator / desktop → localhost
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  static String get v1 => '$apiBaseUrl/v1';
}
