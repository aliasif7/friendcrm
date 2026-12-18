import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/services/share_ingest.dart';

Contact _c({
  required String id,
  required String name,
  String? instagramHandle,
}) {
  return Contact.fromJson({
    'id': id,
    'name': name,
    'instagramHandle': instagramHandle,
    'warmth': 'no_cadence',
    'createdAt': '2026-12-07T00:00:00.000Z',
    'updatedAt': '2026-12-07T00:00:00.000Z',
  });
}

void main() {
  final people = [
    _c(id: '1', name: 'Sam Patel'),
    _c(id: '2', name: 'Samantha Lee'),
    _c(id: '3', name: 'Alex Kim', instagramHandle: 'bali.alex'),
    _c(id: '4', name: 'Jordan'),
  ];

  test('empty query returns no rows', () {
    expect(contactsMatchingNameQuery('', people), isEmpty);
    expect(contactsMatchingNameQuery('   ', people), isEmpty);
  });

  test('prefix and contains match names, exact first', () {
    final hits = contactsMatchingNameQuery('sam', people);
    expect(hits.map((c) => c.id).toList(), ['1', '2']);
  });

  test('matches last-name token prefix', () {
    final hits = contactsMatchingNameQuery('pat', people);
    expect(hits.single.id, '1');
  });

  test('matches instagram handle with or without @', () {
    expect(contactsMatchingNameQuery('bali', people).single.id, '3');
    expect(contactsMatchingNameQuery('@bali.alex', people).single.id, '3');
  });

  test('share interpret body includes contact name with a photo', () {
    final body = shareInterpretBody(
      const SharePayload(
        imageBytes: null,
        contactName: ' Jordan Lee ',
        text: 'Started at Stripe',
      ),
    );
    expect(body['contactName'], 'Jordan Lee');
    expect(body['text'], 'Started at Stripe');
  });
}
