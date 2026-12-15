import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/services/push_service.dart';

void main() {
  group('isApnsTokenMissingError', () {
    test('matches FirebaseException code apns-token-not-set', () {
      final error = FirebaseException(
        plugin: 'firebase_messaging',
        code: 'apns-token-not-set',
        message: 'APNS token has not been set yet.',
      );
      expect(isApnsTokenMissingError(error), isTrue);
    });

    test('matches string form shown in UI when exception is stringified', () {
      expect(
        isApnsTokenMissingError(
          Exception('[firebase_messaging/apns-token-not-set] APNS token has not been set yet.'),
        ),
        isTrue,
      );
    });

    test('does not match unrelated errors', () {
      expect(
        isApnsTokenMissingError(FirebaseException(
          plugin: 'firebase_messaging',
          code: 'unknown',
          message: 'something else',
        )),
        isFalse,
      );
      expect(isApnsTokenMissingError(Exception('network down')), isFalse);
    });
  });

  group('waitForApnsToken', () {
    test('returns token once getAPNSToken succeeds after retries', () async {
      var calls = 0;
      final token = await waitForApnsToken(
        attempts: 5,
        delay: Duration.zero,
        getApnsToken: () async {
          calls += 1;
          if (calls < 3) return null;
          return 'apns-device-token';
        },
      );
      expect(token, 'apns-device-token');
      expect(calls, 3);
    });

    test('returns null when APNs never arrives', () async {
      var calls = 0;
      final token = await waitForApnsToken(
        attempts: 4,
        delay: Duration.zero,
        getApnsToken: () async {
          calls += 1;
          return null;
        },
      );
      expect(token, isNull);
      expect(calls, 4);
    });

    test('treats empty string as missing', () async {
      final token = await waitForApnsToken(
        attempts: 2,
        delay: Duration.zero,
        getApnsToken: () async => '',
      );
      expect(token, isNull);
    });
  });

  test('kApnsTokenMissingMessage guides App ID / capability / restart', () {
    expect(kApnsTokenMissingMessage, contains('APNs'));
    expect(kApnsTokenMissingMessage, contains('App ID'));
    expect(kApnsTokenMissingMessage, contains('Push'));
    expect(kApnsTokenMissingMessage, contains('restart'));
    expect(kApnsTokenMissingMessage, isNot(contains('firebase_messaging')));
    expect(kApnsTokenMissingMessage, isNot(contains('apns-token-not-set')));
  });
}
