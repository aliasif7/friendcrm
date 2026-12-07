import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';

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
}
