import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/services/life_update.dart';

Contact _contact({
  String name = 'Jordan Lee',
  String? howYouKnowThem = 'Old coworker from Acme',
  String? notes,
}) {
  final now = DateTime.utc(2026, 12, 16);
  return Contact(
    id: 'c1',
    name: name,
    howYouKnowThem: howYouKnowThem,
    notes: notes,
    warmth: 'warm',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('parseLifeUpdatePaste detects new job with role and company', () {
    final parsed = parseLifeUpdatePaste(
      'Jordan Lee started a new position as PM at Stripe https://www.linkedin.com/in/jordan',
    );
    expect(parsed.updateType, 'new_job');
    expect(parsed.role, 'PM');
    expect(parsed.company, 'Stripe');
    expect(parsed.summary, contains('Stripe'));
    expect(parsed.sourceUrl, contains('linkedin.com'));
  });

  test('parseLifeUpdatePaste detects birthday', () {
    final parsed = parseLifeUpdatePaste('Wish Jordan a happy birthday');
    expect(parsed.updateType, 'birthday');
    expect(parsed.summary, 'Birthday');
  });

  test('parseLifeUpdatePaste detects work anniversary years', () {
    final parsed = parseLifeUpdatePaste(
      'Jordan is celebrating 5 years at Figma',
    );
    expect(parsed.updateType, 'anniversary');
    expect(parsed.years, 5);
    expect(parsed.company, 'Figma');
    expect(parsed.summary, '5 years at Figma');
  });

  test('buildLifeUpdateTexts names the company and stays casual', () {
    final contact = _contact();
    final parsed = parseLifeUpdatePaste(
      'Jordan started a new position as PM at Stripe',
    );
    final options = buildLifeUpdateTexts(contact, parsed);
    expect(options.length, 3);
    for (final o in options) {
      expect(o.body.contains('Jordan') || o.body.contains('Stripe'), isTrue);
      expect(o.body.contains('—'), isFalse);
      expect(o.body.toLowerCase().contains('hope this message finds you'), isFalse);
    }
  });

  test('buildLifeUpdateTexts birthday uses first name', () {
    final options = buildLifeUpdateTexts(
      _contact(name: 'Alex Rivera', howYouKnowThem: 'College roommate'),
      parseLifeUpdatePaste('Happy birthday Alex'),
    );
    expect(options.first.body, contains('Alex'));
    expect(options.first.body.toLowerCase(), contains('birthday'));
  });
}
