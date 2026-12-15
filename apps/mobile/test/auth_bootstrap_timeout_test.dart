import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/services/api_client.dart';
import 'package:friend_crm/services/token_store.dart';
import 'package:friend_crm/state/auth_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ApiClient timeouts', () {
    test('hung HTTP call becomes ApiException timeout', () async {
      final client = ApiClient(
        getAccessToken: () async => 'access',
        refreshTokens: () async => false,
        timeout: const Duration(milliseconds: 40),
        httpClient: MockClient((request) async {
          await Future<void>.delayed(const Duration(seconds: 5));
          return http.Response('{}', 200);
        }),
      );

      expect(
        () => client.request('GET', '/me'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'timeout')
              .having((e) => e.statusCode, 'statusCode', 408),
        ),
      );
    });
  });

  group('AuthState.bootstrap', () {
    test('no tokens finishes quickly as logged out', () async {
      final tokens = TokenStore.memory();
      final auth = AuthState(
        tokens,
        client: ApiClient(
          getAccessToken: tokens.getAccessToken,
          refreshTokens: () async => false,
          httpClient: MockClient((_) async => http.Response('{}', 500)),
        ),
      );

      await auth.bootstrap();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.loading, isFalse);
    });

    test('hung /me falls through to login and clears tokens', () async {
      final tokens = TokenStore.memory({
        'access_token': 'stale-access',
        'refresh_token': 'stale-refresh',
      });
      final auth = AuthState(
        tokens,
        bootstrapTimeout: const Duration(milliseconds: 80),
        client: ApiClient(
          getAccessToken: tokens.getAccessToken,
          refreshTokens: () async => false,
          timeout: const Duration(seconds: 5),
          httpClient: MockClient((request) async {
            await Future<void>.delayed(const Duration(seconds: 5));
            return http.Response('{}', 200);
          }),
        ),
      );

      await auth.bootstrap();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.loading, isFalse);
      expect(await tokens.getAccessToken(), isNull);
      expect(await tokens.getRefreshToken(), isNull);
    });

    test('failed refresh clears session instead of spinning', () async {
      final tokens = TokenStore.memory({
        'access_token': 'bad-access',
        'refresh_token': 'bad-refresh',
      });
      late final AuthState auth;
      auth = AuthState(
        tokens,
        client: ApiClient(
          getAccessToken: tokens.getAccessToken,
          refreshTokens: () => auth.refreshSession(),
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/me')) {
              return http.Response(
                jsonEncode({
                  'error': {'code': 'unauthorized', 'message': 'nope'},
                }),
                401,
              );
            }
            if (request.url.path.endsWith('/auth/refresh')) {
              return http.Response(
                jsonEncode({
                  'error': {'code': 'unauthorized', 'message': 'expired'},
                }),
                401,
              );
            }
            return http.Response('{}', 500);
          }),
        ),
      );

      await auth.bootstrap();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.loading, isFalse);
      expect(await tokens.getAccessToken(), isNull);
      expect(await tokens.getRefreshToken(), isNull);
    });
  });
}
