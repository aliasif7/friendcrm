import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dark mode is the default. Light mode is optional and remembered locally.
class ThemeController extends ChangeNotifier {
  ThemeController({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ember_appearance';

  final FlutterSecureStorage _storage;
  ThemeMode mode = ThemeMode.dark;

  bool get isLight => mode == ThemeMode.light;

  Future<void> load() async {
    try {
      final stored = await _storage.read(key: _key);
      mode = stored == 'light' ? ThemeMode.light : ThemeMode.dark;
    } catch (_) {
      mode = ThemeMode.dark;
    }
    notifyListeners();
  }

  Future<void> setLight(bool light) async {
    mode = light ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      await _storage.write(key: _key, value: light ? 'light' : 'dark');
    } catch (_) {
      // Preference is local convenience; the session still follows [mode].
    }
  }
}
