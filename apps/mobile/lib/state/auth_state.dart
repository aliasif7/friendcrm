import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/user.dart';
import '../services/api_client.dart';
import '../services/token_store.dart';

class AuthState extends ChangeNotifier {
  AuthState(
    this._tokens, {
    ApiClient? client,
    this.bootstrapTimeout = defaultBootstrapTimeout,
  }) {
    _client = client ??
        ApiClient(
          getAccessToken: _tokens.getAccessToken,
          refreshTokens: refreshSession,
        );
  }

  /// Hard ceiling for session restore so `/me` / refresh cannot block first paint forever.
  static const Duration defaultBootstrapTimeout = Duration(seconds: 15);

  final TokenStore _tokens;
  late final ApiClient _client;
  final Duration bootstrapTimeout;

  AppUser? user;
  bool loading = true;
  String? error;

  ApiClient get client => _client;
  bool get isAuthenticated => user != null;

  Future<void> bootstrap() async {
    loading = true;
    notifyListeners();
    try {
      await _restoreSession().timeout(bootstrapTimeout);
    } on TimeoutException {
      debugPrint('Auth bootstrap timed out; falling through to login');
      user = null;
      await _tokens.clear();
    } catch (e) {
      debugPrint('Auth bootstrap failed: $e');
      user = null;
      await _tokens.clear();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _restoreSession() async {
    final access = await _tokens.getAccessToken();
    final refresh = await _tokens.getRefreshToken();
    if (access == null && refresh == null) {
      user = null;
      return;
    }
    try {
      final json = await _client.request('GET', '/me');
      user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
    } catch (_) {
      final ok = await refreshSession();
      if (ok) {
        final json = await _client.request('GET', '/me');
        user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
      } else {
        user = null;
        await _tokens.clear();
      }
    }
  }

  Future<bool> refreshSession() async {
    final refresh = await _tokens.getRefreshToken();
    if (refresh == null) return false;
    try {
      final json = await _client.request(
        'POST',
        '/auth/refresh',
        body: {'refreshToken': refresh},
        auth: false,
        retryOn401: false,
      );
      await _tokens.saveTokens(
        accessToken: json['accessToken'] as String,
        refreshToken: json['refreshToken'] as String,
      );
      user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signup({
    required String email,
    required String password,
    String? timezone,
    String? displayName,
  }) async {
    error = null;
    notifyListeners();
    final json = await _client.request(
      'POST',
      '/auth/signup',
      auth: false,
      body: {
        'email': email,
        'password': password,
        if (timezone != null) 'timezone': timezone,
        if (displayName != null) 'displayName': displayName,
      },
    );
    await _acceptAuth(json);
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    error = null;
    notifyListeners();
    final json = await _client.request(
      'POST',
      '/auth/login',
      auth: false,
      body: {'email': email, 'password': password},
    );
    await _acceptAuth(json);
  }

  Future<void> _acceptAuth(Map<String, dynamic> json) async {
    await _tokens.saveTokens(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
    );
    user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> forgotPassword(String email) async {
    await _client.request(
      'POST',
      '/auth/forgot-password',
      auth: false,
      body: {'email': email},
    );
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _client.request(
      'POST',
      '/auth/reset-password',
      auth: false,
      body: {'token': token, 'newPassword': newPassword},
    );
  }

  Future<void> updateMe({
    String? timezone,
    String? displayName,
    bool? dailyReminderEnabled,
    String? dailyReminderTime,
  }) async {
    final json = await _client.request(
      'PATCH',
      '/me',
      body: {
        if (timezone != null) 'timezone': timezone,
        if (displayName != null) 'displayName': displayName,
        if (dailyReminderEnabled != null)
          'dailyReminderEnabled': dailyReminderEnabled,
        if (dailyReminderTime != null) 'dailyReminderTime': dailyReminderTime,
      },
    );
    user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> registerDevice(String token, String platform) async {
    await _client.request(
      'POST',
      '/me/devices',
      body: {'token': token, 'platform': platform},
    );
  }

  Future<void> unregisterDevice(String token) async {
    await _client.request(
      'DELETE',
      '/me/devices',
      body: {'token': token},
    );
  }

  Future<void> logout() async {
    final refresh = await _tokens.getRefreshToken();
    try {
      await _client.request(
        'POST',
        '/auth/logout',
        body: {if (refresh != null) 'refreshToken': refresh},
      );
    } catch (_) {
      // still clear local session
    }
    await _tokens.clear();
    user = null;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await _client.request('DELETE', '/me');
    await _tokens.clear();
    user = null;
    notifyListeners();
  }
}
