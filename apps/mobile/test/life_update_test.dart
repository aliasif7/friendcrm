import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/services/life_update.dart';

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

  test('parseLifeUpdatePaste freeform other keeps the typed moment', () {
    final parsed = parseLifeUpdatePaste('Adopted a puppy named Mochi');
    expect(parsed.updateType, LifeUpdateType.other);
    expect(parsed.summary, 'Adopted a puppy named Mochi');
    expect(lifeUpdateTypeLabel(LifeUpdateType.other), 'Something else');
    expect(lifeUpdateTypeLabel(LifeUpdateType.travel), 'Travel');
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
