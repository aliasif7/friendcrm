import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/cadence.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/models/contact_group.dart';
import 'package:friend_crm/models/user.dart';
import 'package:friend_crm/theme/warm_copy.dart';
import 'package:friend_crm/theme/warmth.dart';

void main() {
  test('ReachOutEvent distinguishes snooze, hello, and life update', () {
    final hello = ReachOutEvent.fromJson({
      'id': '00000000-0000-0000-0000-000000000011',
      'contactId': '00000000-0000-0000-0000-000000000001',
      'kind': 'reach_out',
      'contactedAt': '2026-12-07T00:00:00.000Z',
      'note': 'Coffee',
    });
    expect(hello.isReachOut, isTrue);
    expect(hello.isSnooze, isFalse);
    expect(hello.isLifeUpdate, isFalse);

    final defer = ReachOutEvent.fromJson({
      'id': '00000000-0000-0000-0000-000000000012',
      'contactId': '00000000-0000-0000-0000-000000000001',
      'kind': 'snooze',
      'contactedAt': '2026-12-08T00:00:00.000Z',
      'snoozeDays': 3,
    });
    expect(defer.isSnooze, isTrue);
    expect(defer.isReachOut, isFalse);
    expect(defer.snoozeDays, 3);

    final life = ReachOutEvent.fromJson({
      'id': '00000000-0000-0000-0000-000000000014',
      'contactId': '00000000-0000-0000-0000-000000000001',
      'kind': 'life_update',
      'contactedAt': '2026-12-10T00:00:00.000Z',
      'note': 'Started as PM at Stripe',
      'updateType': 'new_job',
      'sourceUrl': 'https://linkedin.com/in/jordan',
      'imageData': 'abc123',
    });
    expect(life.isLifeUpdate, isTrue);
    expect(life.isReachOut, isFalse);
    expect(life.isSnooze, isFalse);
    expect(life.updateType, 'new_job');
    expect(life.hasImage, isTrue);
    expect(life.imageData, 'abc123');

    final legacy = ReachOutEvent.fromJson({
      'id': '00000000-0000-0000-0000-000000000013',
      'contactId': '00000000-0000-0000-0000-000000000001',
      'contactedAt': '2026-12-09T00:00:00.000Z',
    });
    expect(legacy.kind, 'reach_out');
    expect(legacy.isReachOut, isTrue);
  });

  test('Contact.fromJson parses warmth, photo, and dates', () {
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
      'photoData': 'abc123',
      'warmth': 'never',
      'homeBucket': 'overdue',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });

    expect(contact.name, 'Sam');
    expect(contact.warmth, 'never');
    expect(contact.homeBucket, 'overdue');
    expect(contact.photoData, 'abc123');
    expect(contact.isArchived, isFalse);
  });

  test('HomeBuckets.fromJson includes warm and reachOut order', () {
    Map<String, dynamic> contactJson({
      required String id,
      required String name,
      required String warmth,
      required String bucket,
      String? nextDueAt,
    }) =>
        {
          'id': id,
          'name': name,
          'warmth': warmth,
          'homeBucket': bucket,
          'nextDueAt': nextDueAt,
          'createdAt': '2026-12-07T00:00:00.000Z',
          'updatedAt': '2026-12-07T00:00:00.000Z',
        };

    final home = HomeBuckets.fromJson({
      'overdue': [
        contactJson(
          id: '00000000-0000-0000-0000-000000000001',
          name: 'Over',
          warmth: 'overdue',
          bucket: 'overdue',
          nextDueAt: '2026-11-01T00:00:00.000Z',
        ),
      ],
      'due': [
        contactJson(
          id: '00000000-0000-0000-0000-000000000002',
          name: 'Due',
          warmth: 'due',
          bucket: 'due',
          nextDueAt: '2026-12-06T00:00:00.000Z',
        ),
      ],
      'upcoming': [
        contactJson(
          id: '00000000-0000-0000-0000-000000000003',
          name: 'Soon',
          warmth: 'warm',
          bucket: 'upcoming',
          nextDueAt: '2026-12-10T00:00:00.000Z',
        ),
      ],
      'warm': [
        contactJson(
          id: '00000000-0000-0000-0000-000000000004',
          name: 'Steady',
          warmth: 'warm',
          bucket: 'ok',
          nextDueAt: '2026-12-30T00:00:00.000Z',
        ),
      ],
      'dueGroups': [
        {
          'id': '00000000-0000-0000-0000-0000000000aa',
          'name': 'College',
          'cadenceDays': 30,
          'warmth': 'due',
          'homeBucket': 'due',
          'memberCount': 2,
          'members': [],
          'createdAt': '2026-12-07T00:00:00.000Z',
          'updatedAt': '2026-12-07T00:00:00.000Z',
        },
      ],
      'upcomingGroups': [],
      'activeCount': 4,
      'okCount': 1,
    });

    expect(home.bucketsEmpty, isFalse);
    expect(home.warm, hasLength(1));
    expect(home.reachOut.map((c) => c.name).toList(), ['Over', 'Due']);
    expect(home.dueGroups, hasLength(1));
    expect(home.dueGroups.first.name, 'College');
    expect(home.hasAnyContacts, isTrue);
  });

  test('ContactGroup.fromJson parses members and due state', () {
    final group = ContactGroup.fromJson({
      'id': '00000000-0000-0000-0000-0000000000bb',
      'name': 'Mentors',
      'notes': 'Quarterly check-in',
      'cadenceDays': 90,
      'lastMessagedAt': null,
      'nextDueAt': '2026-12-15T00:00:00.000Z',
      'mutedUntil': null,
      'warmth': 'never',
      'homeBucket': 'overdue',
      'memberCount': 1,
      'members': [
        {
          'contactId': '00000000-0000-0000-0000-000000000001',
          'name': 'Sam',
          'photoData': null,
          'warmth': 'warm',
          'homeBucket': 'ok',
        },
      ],
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });

    expect(group.name, 'Mentors');
    expect(group.isDue, isTrue);
    expect(group.members, hasLength(1));
    expect(group.members.first.name, 'Sam');
    expect(homeSectionTitle('groups'), 'Groups to message');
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
    expect(kCadencePresets['semiannual'], 180);
    expect(kDefaultContactCadenceDays, 180);
    expect(cadencePresetForDays(30), 'monthly');
    expect(cadencePresetForDays(180), 'semiannual');
    expect(cadencePresetForDays(12), 'custom');
    expect(cadenceDaysForPreset('none'), isNull);
    expect(cadenceDaysForPreset('weekly'), 7);
    expect(cadenceDaysForPreset('custom', customDays: 21), 21);
    expect(resolveCadenceDays('weekly', ''), 7);
    expect(resolveCadenceDays('none', ''), isNull);
    expect(resolveCadenceDays('custom', '21'), 21);
    expect(() => resolveCadenceDays('custom', '0'), throwsFormatException);
    expect(kWarmthStatuses.contains('upcoming'), isFalse);
    expect(kHomeBuckets.contains('upcoming'), isTrue);
  });

  test('gold glow means reach out, not warm connection', () {
    expect(
      glowWarmthFor(warmth: 'overdue', homeBucket: 'overdue'),
      GlowWarmth.warm,
    );
    expect(glowWarmthFor(warmth: 'due', homeBucket: 'due'), GlowWarmth.warm);
    expect(glowWarmthFor(warmth: 'never', homeBucket: 'overdue'), GlowWarmth.warm);
    // Snooze defer: leave gold glow without logging a reach-out
    expect(
      glowWarmthFor(warmth: 'warm', homeBucket: 'upcoming'),
      GlowWarmth.cooling,
    );
    expect(glowWarmthFor(warmth: 'never', homeBucket: 'upcoming'), GlowWarmth.cooling);
    expect(glowWarmthFor(warmth: 'never', homeBucket: 'ok'), GlowWarmth.cold);
    expect(glowWarmthFor(warmth: 'warm', homeBucket: 'ok'), GlowWarmth.cold);
    expect(glowWarmthFor(warmth: 'no_cadence'), GlowWarmth.cold);
    expect(homeSectionTitle('reach_out'), 'Who to message');
    expect(homeSectionTitle('warm'), 'Warm connections');
    expect(homeSectionTitle('overdue').toLowerCase().contains('overdue'), isFalse);
  });

  test('suggested nudge and time left stay warm', () {
    final overdue = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000002',
      'name': 'Priya',
      'warmth': 'overdue',
      'homeBucket': 'overdue',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });
    expect(suggestedNudge(overdue), "It's been a while with Priya");
    expect(suggestedNudge(overdue).toUpperCase().contains('OVERDUE'), isFalse);
    expect(warmthLabel(overdue), 'Reach out');

    final upcoming = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000003',
      'name': 'Alex',
      'warmth': 'warm',
      'homeBucket': 'upcoming',
      'nextDueAt': '2026-12-10T15:00:00.000Z',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });
    final left = timeUntilReachOut(
      upcoming,
      now: DateTime.parse('2026-12-07T15:00:00.000Z'),
    );
    expect(left, 'in 3 days');
    expect(suggestedNudge(upcoming, now: DateTime.parse('2026-12-07T15:00:00.000Z')), 'Next check-in in 3 days');

    final warm = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000004',
      'name': 'Jordan',
      'warmth': 'warm',
      'homeBucket': 'ok',
      'cadenceDays': 30,
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });
    expect(suggestedNudge(warm), 'Connection feels steady');
    expect(warmthLabel(warm), 'Warm');
    expect(contactStatusLabel(warm), 'Warm');
    expect(contactStatusLabel(upcoming), 'Warm');
    expect(lastHelloLabel(warm), 'Not noted yet');
    expect(preferredChannelLabel('text'), 'Text');
    expect(preferredChannelLabel('email'), 'Email');
    expect(cadenceRhythmLabel(30), 'Monthly');
    expect(cadenceRhythmLabel(180), 'Every 6 months');
    expect(cadenceRhythmLabel(14), 'Every 2 weeks');
    expect(cadenceRhythmLabel(45), 'Every 45 days');
    expect(
      nextHelloLabel(
        upcoming,
        now: DateTime.parse('2026-12-07T15:00:00.000Z'),
      ),
      'Dec 10 · in 3 days',
    );
  });
}
