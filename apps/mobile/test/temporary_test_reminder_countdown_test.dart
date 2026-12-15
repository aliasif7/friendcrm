import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/temporary/test_reminder_control.dart';

void main() {
  group('testReminderSecondsRemaining', () {
    test('returns full delay when sendAt is in the future', () {
      final now = DateTime.utc(2026, 12, 15, 12, 0, 0);
      final sendAt = now.add(const Duration(seconds: 30));
      expect(testReminderSecondsRemaining(sendAt, now), 30);
    });

    test('ceils partial seconds so the display does not drop early', () {
      final now = DateTime.utc(2026, 12, 15, 12, 0, 0);
      final sendAt = now.add(const Duration(milliseconds: 1500));
      expect(testReminderSecondsRemaining(sendAt, now), 2);
    });

    test('returns 0 at or after sendAt', () {
      final sendAt = DateTime.utc(2026, 12, 15, 12, 0, 30);
      expect(
        testReminderSecondsRemaining(sendAt, sendAt),
        0,
      );
      expect(
        testReminderSecondsRemaining(
          sendAt,
          sendAt.add(const Duration(seconds: 2)),
        ),
        0,
      );
    });
  });
}
