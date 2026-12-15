import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/cadence.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/models/user.dart';
import 'package:friend_crm/theme/warm_copy.dart';
import 'package:friend_crm/theme/warmth.dart';

void main() {
  test('Contact.fromJson parses warmth and dates', () {
    final contact = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000001',
      'name': 'Sam',
      'howYouKnowThem': 'Work',
      'notes': null,
      'email': null,
      'phone': null,
      'preferredChannel': 'text',
      'cadenceDays': 30,
      'lastContactedAt': null,
      'nextDueAt': '2026-12-07T00:00:00.000Z',
      'archivedAt': null,
      'mutedUntil': null,
      'warmth': 'never',
      'homeBucket': 'overdue',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });

    expect(contact.name, 'Sam');
    expect(contact.warmth, 'never');
    expect(contact.homeBucket, 'overdue');
    expect(contact.isArchived, isFalse);
  });

  test('HomeBuckets.fromJson uses activeCount for empty-state', () {
    final emptyNudge = HomeBuckets.fromJson({
      'overdue': [],
      'due': [],
      'upcoming': [],
      'activeCount': 2,
      'okCount': 1,
    });
    expect(emptyNudge.bucketsEmpty, isTrue);
    expect(emptyNudge.hasAnyContacts, isTrue);
    expect(emptyNudge.activeCount, 2);
    expect(emptyNudge.okCount, 1);

    final trulyEmpty = HomeBuckets.fromJson({
      'overdue': [],
      'due': [],
      'upcoming': [],
    });
    expect(trulyEmpty.hasAnyContacts, isFalse);
  });

  test('AppUser daily reminder defaults off', () {
    final fresh = AppUser.fromJson({
      'id': '00000000-0000-0000-0000-000000000002',
      'email': 'sam@example.com',
      'timezone': 'UTC',
    });
    expect(fresh.dailyReminderEnabled, isFalse);
    expect(fresh.dailyReminderTime, '09:00');

    final enabled = AppUser.fromJson({
      'id': '00000000-0000-0000-0000-000000000002',
      'email': 'sam@example.com',
      'timezone': 'America/New_York',
      'dailyReminderEnabled': true,
      'dailyReminderTime': '18:30',
    });
    expect(enabled.dailyReminderEnabled, isTrue);
    expect(enabled.dailyReminderTime, '18:30');
  });

  test('cadence presets match API contract', () {
    expect(kCadencePresets['weekly'], 7);
    expect(kCadencePresets['biweekly'], 14);
    expect(kCadencePresets['monthly'], 30);
    expect(kCadencePresets['quarterly'], 90);
    expect(cadencePresetForDays(30), 'monthly');
    expect(cadencePresetForDays(12), 'custom');
    expect(cadenceDaysForPreset('none'), isNull);
    expect(cadenceDaysForPreset('weekly'), 7);
    expect(cadenceDaysForPreset('custom', customDays: 21), 21);
    expect(kWarmthStatuses.contains('upcoming'), isFalse);
    expect(kHomeBuckets.contains('upcoming'), isTrue);
  });

  test('glow warmth follows recency without overdue labels', () {
    expect(glowWarmthFor(warmth: 'warm'), GlowWarmth.warm);
    expect(glowWarmthFor(warmth: 'due', homeBucket: 'due'), GlowWarmth.cooling);
    expect(glowWarmthFor(warmth: 'warm', homeBucket: 'upcoming'), GlowWarmth.cooling);
    expect(glowWarmthFor(warmth: 'overdue', homeBucket: 'overdue'), GlowWarmth.cold);
    expect(glowWarmthFor(warmth: 'never', homeBucket: 'overdue'), GlowWarmth.cold);
    expect(homeSectionTitle('overdue'), "It's been a while");
    expect(homeSectionTitle('overdue').toLowerCase().contains('overdue'), isFalse);
  });

  test('suggested nudge stays warm', () {
    final contact = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000002',
      'name': 'Priya',
      'warmth': 'overdue',
      'homeBucket': 'overdue',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });
    expect(suggestedNudge(contact), "It's been a while with Priya");
    expect(suggestedNudge(contact).toUpperCase().contains('OVERDUE'), isFalse);
  });
}
