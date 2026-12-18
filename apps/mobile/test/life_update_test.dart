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
    expect(parsed.updateType, LifeUpdateType.newJob);
    expect(parsed.role, 'PM');
    expect(parsed.company, 'Stripe');
    expect(parsed.summary, contains('Stripe'));
    expect(parsed.sourceUrl, contains('linkedin.com'));
  });

  test('parseLifeUpdatePaste detects birthday', () {
    final parsed = parseLifeUpdatePaste('Wish Jordan a happy birthday');
    expect(parsed.updateType, LifeUpdateType.birthday);
    expect(parsed.summary, 'Birthday');
  });

  test('parseLifeUpdatePaste detects work anniversary years', () {
    final parsed = parseLifeUpdatePaste(
      'Jordan is celebrating 5 years at Figma',
    );
    expect(parsed.updateType, LifeUpdateType.anniversary);
    expect(parsed.years, 5);
    expect(parsed.company, 'Figma');
    expect(parsed.summary, '5 years at Figma');
  });

  test('parseLifeUpdatePaste detects travel dump as Went to place', () {
    final parsed = parseLifeUpdatePaste(
      'photo dump from Bali trip https://www.instagram.com/p/xyz/',
    );
    expect(parsed.updateType, LifeUpdateType.travel);
    expect(parsed.summary, 'Went to Bali');
    expect(parsed.sourceUrl, contains('instagram.com'));
  });

  test('parseLifeUpdatePaste treats a lowercase Yosemite comment as travel', () {
    final parsed = parseLifeUpdatePaste('they went to yosemite');
    expect(parsed.updateType, LifeUpdateType.travel);
    expect(parsed.summary, 'Went to Yosemite');
  });

  test('preferredLifeUpdateText keeps a Yosemite comment over a generic photo read', () {
    expect(
      preferredLifeUpdateText(
        userText: 'they went to yosemite',
        suggested: 'Life update',
      ),
      'they went to yosemite',
    );
    expect(
      preferredLifeUpdateText(
        userText: 'they went to yosemite',
        suggested: 'Went camping',
      ),
      'they went to yosemite',
    );
    expect(
      preferredLifeUpdateText(
        userText: 'they went to yosemite',
        suggested: 'Went camping in Yosemite',
      ),
      'Went camping in Yosemite',
    );
    expect(isPlaceholderLifeUpdateSummary('Life update'), isTrue);
  });

  test('picture updates draft from the saved description', () {
    final options = buildLifeUpdateTexts(
      _contact(name: 'Zako Abrahim'),
      const ParsedLifeUpdate(
        updateType: LifeUpdateType.other,
        summary: 'Camping by a lake, and they went to Yosemite',
      ),
    );
    expect(options[1].body.toLowerCase(), contains('yosemite'));
    expect(options[1].body.toLowerCase(), isNot(contains('life update')));
    expect(options[2].body.toLowerCase(), contains('yosemite'));
  });

  test('buildLifeUpdateTexts mentions Yosemite from the saved comment', () {
    final options = buildLifeUpdateTexts(
      _contact(name: 'Zako Abraham'),
      parseLifeUpdatePaste('they went to yosemite'),
    );
    expect(options[1].body.toLowerCase(), contains('yosemite'));
    expect(options[2].body.toLowerCase(), contains('yosemite'));
    expect(options[1].body.toLowerCase(), isNot(contains('your life update')));
  });

  test('parseLifeUpdatePaste freeform other keeps the typed moment', () {
    final parsed = parseLifeUpdatePaste('Adopted a puppy named Mochi');
    expect(parsed.updateType, LifeUpdateType.other);
    expect(parsed.summary, 'Adopted a puppy named Mochi');
    expect(lifeUpdateTypeLabel(LifeUpdateType.other), 'Something else');
    expect(lifeUpdateTypeLabel(LifeUpdateType.travel), 'Travel');
  });

  test(
    'buildLifeUpdateTexts leads with been a minute then update-tied drafts',
    () {
      final contact = _contact();
      final parsed = parseLifeUpdatePaste(
        'Jordan started a new position as PM at Stripe',
      );
      final options = buildLifeUpdateTexts(contact, parsed);
      expect(options.length, 3);
      expect(options.first.id, 'been_a_minute');
      expect(options.first.body.toLowerCase(), contains('been a minute'));
      expect(
        options[1].body.contains('Stripe') || options[1].body.contains('PM'),
        isTrue,
      );
      expect(
        options[2].body.contains('Stripe') || options[2].body.contains('PM'),
        isTrue,
      );
      for (final o in options) {
        expect(o.body.contains('—'), isFalse);
      }
    },
  );

  test('spokenUpdateMention rewrites a third-person moment', () {
    expect(
      spokenUpdateMention('Broke her nail and then fixed it'),
      'you broke your nail and then fixed it',
    );
    expect(spokenUpdateMention('Went to Bali'), 'you went to Bali');
    expect(
      spokenUpdateMention('New apartment downtown'),
      'your new apartment downtown',
    );
  });

  test('buildLifeUpdateTexts other updates sound like spoken sentences', () {
    final options = buildLifeUpdateTexts(
      _contact(name: 'Aeshnah', howYouKnowThem: 'hinge'),
      const ParsedLifeUpdate(
        updateType: LifeUpdateType.other,
        summary: 'Broke her nail and then fixed it',
      ),
    );
    expect(options.length, 3);
    expect(options[1].label, 'Your update');
    expect(options[2].label, 'Ask about it');
    expect(
      options[1].body,
      'Hey Aeshnah! I saw you broke your nail and then fixed it. Would love to hear more.',
    );
    expect(
      options[2].body,
      'Hey Aeshnah, I saw you broke your nail and then fixed it. Free to catch up soon?',
    );
    for (final o in options) {
      expect(o.body.contains('('), isFalse);
      expect(o.body.toLowerCase().contains('saw this:'), isFalse);
      expect(o.label.contains('…'), isFalse);
    }
  });

  test('buildLifeUpdateTexts birthday keeps been a minute first', () {
    final options = buildLifeUpdateTexts(
      _contact(name: 'Alex Rivera', howYouKnowThem: 'College roommate'),
      parseLifeUpdatePaste('Happy birthday Alex'),
    );
    expect(options.first.id, 'been_a_minute');
    expect(options[1].body.toLowerCase(), contains('birthday'));
    expect(options[1].body, contains('Alex'));
  });

  test('parsedLifeUpdateFromEvent keeps type and re-parses company', () {
    final event = ReachOutEvent(
      id: 'e1',
      contactId: 'c1',
      kind: 'life_update',
      contactedAt: DateTime.utc(2026, 12, 16),
      note: 'Started as PM at Stripe',
      updateType: LifeUpdateType.newJob,
    );
    final parsed = parsedLifeUpdateFromEvent(event);
    expect(parsed.updateType, LifeUpdateType.newJob);
    expect(parsed.summary, 'Started as PM at Stripe');
    expect(parsed.company, 'Stripe');
    expect(parsed.role, 'PM');
  });

  test('lifeUpdateSourceFromUrl tags LinkedIn, Instagram, and manual', () {
    expect(
      lifeUpdateSourceFromUrl('https://www.linkedin.com/posts/abc'),
      LifeUpdateSource.linkedin,
    );
    expect(
      lifeUpdateSourceFromUrl('https://www.instagram.com/p/xyz/'),
      LifeUpdateSource.instagram,
    );
    expect(
      lifeUpdateSourceFromUrl('https://www.instagram.com/sam/'),
      LifeUpdateSource.instagram,
    );
    expect(lifeUpdateSourceFromUrl(null), LifeUpdateSource.manual);
    expect(lifeUpdateSourceFromUrl(''), LifeUpdateSource.manual);
    expect(
      lifeUpdateSourceFromUrl('https://example.com/post'),
      LifeUpdateSource.manual,
    );
    expect(lifeUpdateSourceLabel(LifeUpdateSource.linkedin), 'LinkedIn');
    expect(lifeUpdateSourceLabel(LifeUpdateSource.instagram), 'Instagram');
    expect(lifeUpdateSourceLabel(LifeUpdateSource.manual), 'Manual');
  });
}
