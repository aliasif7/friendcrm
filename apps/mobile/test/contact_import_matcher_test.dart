import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/models/device_contact_candidate.dart';
import 'package:friend_crm/services/contact_import_matcher.dart';

Contact _ember({
  required String id,
  required String name,
  String? phone,
  String? email,
  String? howYouKnowThem,
  String? notes,
}) {
  return Contact.fromJson({
    'id': id,
    'name': name,
    'phone': phone,
    'email': email,
    'howYouKnowThem': howYouKnowThem,
    'notes': notes,
    'warmth': 'no_cadence',
    'createdAt': '2026-12-07T00:00:00.000Z',
    'updatedAt': '2026-12-07T00:00:00.000Z',
  });
}

void main() {
  test('normalizePhoneKey strips formatting and country code tail', () {
    expect(normalizePhoneKey('+1 (555) 123-4567'), '5551234567');
    expect(normalizePhoneKey('555-123-4567'), '5551234567');
    expect(normalizePhoneKey('   '), isNull);
    expect(normalizePhoneKey(null), isNull);
  });

  test('normalizeEmailKey lowercases and rejects empty/broken', () {
    expect(normalizeEmailKey(' Sam@Example.COM '), 'sam@example.com');
    expect(normalizeEmailKey('not-an-email'), isNull);
    expect(normalizeEmailKey('@x.com'), isNull);
    expect(normalizeEmailKey(''), isNull);
  });

  test('phone or email match marks already in Ember', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(
        id: '1',
        name: 'Priya',
        phone: '555-111-2222',
        email: 'priya@example.com',
      ),
    ]);

    expect(
      index.alreadyExists(
        const DeviceContactCandidate(
          id: 'd1',
          name: 'Someone Else',
          phone: '+1 555 111 2222',
        ),
      ),
      isTrue,
    );
    expect(
      index.alreadyExists(
        const DeviceContactCandidate(
          id: 'd2',
          name: 'Other',
          email: 'PRIYA@example.com',
        ),
      ),
      isTrue,
    );
  });

  test('findDetailMatch returns the shared phone or email contact', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(
        id: '1',
        name: 'Priya',
        phone: '555-111-2222',
        email: 'priya@example.com',
      ),
    ]);

    final byPhone = index.findDetailMatch(phone: '+1 555 111 2222');
    expect(byPhone, isNotNull);
    expect(byPhone!.contact.id, '1');
    expect(byPhone.kind, DetailMatchKind.phone);

    final byEmail = index.findDetailMatch(email: 'PRIYA@example.com');
    expect(byEmail, isNotNull);
    expect(byEmail!.contact.id, '1');
    expect(byEmail.kind, DetailMatchKind.email);

    expect(
      index.findDetailMatch(phone: '555-111-2222', excludeId: '1'),
      isNull,
    );
  });

  test('same name with different phones stays distinct', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(id: '1', name: 'Alex', phone: '555-000-0001'),
    ]);

    expect(
      index.alreadyExists(
        const DeviceContactCandidate(
          id: 'd1',
          name: 'Alex',
          phone: '555-000-0002',
        ),
      ),
      isFalse,
    );
    expect(
      index.findDetailMatch(phone: '555-000-0002'),
      isNull,
    );
  });

  test('name-only device contact matches existing name', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(id: '1', name: 'Mom'),
    ]);

    expect(
      index.alreadyExists(
        const DeviceContactCandidate(id: 'd1', name: 'Mom'),
      ),
      isTrue,
    );
    expect(
      index.isNameOnlyDuplicate(
        const DeviceContactCandidate(id: 'd1', name: 'Mom'),
      ),
      isTrue,
    );
    expect(
      index.findDetailMatch(phone: null, email: null),
      isNull,
    );
  });

  test('phone match is not treated as name-only duplicate', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(id: '1', name: 'Priya', phone: '555-111-2222'),
    ]);

    expect(
      index.isNameOnlyDuplicate(
        const DeviceContactCandidate(
          id: 'd1',
          name: 'Someone Else',
          phone: '555-111-2222',
        ),
      ),
      isFalse,
    );
  });

  test('matchDeviceContacts sorts and skips blank names', () {
    final index = ExistingContactIndex.fromContacts([
      _ember(id: '1', name: 'Sam', email: 'sam@example.com'),
    ]);
    final matches = matchDeviceContacts(
      device: const [
        DeviceContactCandidate(id: 'b', name: 'Zoe', phone: '555-9'),
        DeviceContactCandidate(id: 'a', name: '  '),
        DeviceContactCandidate(
          id: 'c',
          name: 'Sam',
          email: 'sam@example.com',
        ),
      ],
      index: index,
    );

    expect(matches.map((m) => m.candidate.name), ['Sam', 'Zoe']);
    expect(matches.first.alreadyInEmber, isTrue);
    expect(matches.last.alreadyInEmber, isFalse);
  });

  test('emberBodyFromDeviceContact defaults to a six-month cadence', () {
    final body = emberBodyFromDeviceContact(
      const DeviceContactCandidate(
        id: 'd1',
        name: ' Jordan Lee ',
        phone: '555-123-4567',
        email: 'Jordan@Example.com',
      ),
    );

    expect(body['name'], 'Jordan Lee');
    expect(body['howYouKnowThem'], 'From your phone');
    expect(body['phone'], '555-123-4567');
    expect(body['email'], 'jordan@example.com');
    expect(body['preferredChannel'], 'text');
    expect(body['cadenceDays'], 180);
  });

  test('rememberImported prevents duplicate spam in one batch', () {
    final index = ExistingContactIndex();
    const first = DeviceContactCandidate(
      id: '1',
      name: 'Kai',
      phone: '555-444-3333',
    );
    expect(index.alreadyExists(first), isFalse);
    index.rememberImported(
      name: first.name,
      phone: first.phone,
      email: first.email,
    );
    expect(
      index.alreadyExists(
        const DeviceContactCandidate(
          id: '2',
          name: 'Kai Copy',
          phone: '5554443333',
        ),
      ),
      isTrue,
    );
  });

  test('mergeIncomingIntoExisting only fills blank fields', () {
    final existing = _ember(
      id: '1',
      name: 'Priya',
      phone: '555-111-2222',
      howYouKnowThem: 'College',
    );
    final patch = mergeIncomingIntoExisting(existing, {
      'name': 'Priya Sharma',
      'phone': '555-999-0000',
      'email': 'priya@example.com',
      'howYouKnowThem': 'From your phone',
      'notes': 'Met at reunion',
      'preferredChannel': 'text',
    });

    expect(patch.containsKey('phone'), isFalse);
    expect(patch.containsKey('howYouKnowThem'), isFalse);
    expect(patch['email'], 'priya@example.com');
    expect(patch['notes'], 'Met at reunion');
    expect(patch['preferredChannel'], 'text');
    expect(patch.containsKey('name'), isFalse);
  });
}
