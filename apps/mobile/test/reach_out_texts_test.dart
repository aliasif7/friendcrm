import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/services/reach_out_texts.dart';
import 'package:friend_crm/services/sms_launcher.dart';
import 'package:url_launcher/url_launcher.dart';

Contact _contact({
  String name = 'Sam Rivera',
  String? phone = '555-123-4567',
  String? notes,
  String? howYouKnowThem,
  String warmth = 'due',
  String? homeBucket = 'due',
  int? cadenceDays = 30,
  DateTime? lastContactedAt,
}) {
  final now = DateTime.utc(2026, 12, 16, 12);
  return Contact(
    id: 'c1',
    name: name,
    howYouKnowThem: howYouKnowThem,
    notes: notes,
    phone: phone,
    cadenceDays: cadenceDays,
    lastContactedAt: lastContactedAt,
    warmth: warmth,
    homeBucket: homeBucket,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('firstNameOf uses the first token', () {
    expect(firstNameOf('Sam Rivera'), 'Sam');
    expect(firstNameOf('  Priya  '), 'Priya');
    expect(firstNameOf(''), 'there');
  });

  test('buildReachOutTexts returns two or three casual options with the name', () {
    final options = buildReachOutTexts(
      _contact(lastContactedAt: DateTime.utc(2026, 12, 10)),
      now: DateTime.utc(2026, 12, 16),
    );
    expect(options.length, inInclusiveRange(2, 3));
    for (final o in options) {
      expect(o.body.contains('Sam'), isTrue);
      expect(o.body.contains('—'), isFalse);
      expect(o.body.length, lessThan(160));
    }
  });

  test('never-contacted people get a reconnect opener', () {
    final options = buildReachOutTexts(
      _contact(warmth: 'never', homeBucket: 'overdue', lastContactedAt: null),
    );
    expect(options.first.id, 'reconnect');
    expect(options.first.body.toLowerCase(), contains('meaning to say hi'));
  });

  test('short howYouKnowThem can personalize an option', () {
    final options = buildReachOutTexts(
      _contact(
        howYouKnowThem: 'college',
        lastContactedAt: DateTime.utc(2026, 12, 1),
      ),
      now: DateTime.utc(2026, 12, 16),
    );
    expect(
      options.any((o) => o.id == 'context' && o.body.contains('college')),
      isTrue,
    );
  });

  test('sanitizePhoneForSms keeps digits and a leading plus', () {
    expect(sanitizePhoneForSms('+1 (555) 123-4567'), '+15551234567');
    expect(sanitizePhoneForSms('  '), isNull);
    expect(sanitizePhoneForSms(null), isNull);
  });

  test('buildSmsUri puts the body in the query', () {
    final uri = buildSmsUri(phone: '+15551234567', body: 'Hey Sam!');
    expect(uri.scheme, 'sms');
    expect(uri.path, '+15551234567');
    expect(uri.queryParameters['body'], 'Hey Sam!');
  });

  test('openSmsComposer opens Messages when a phone is present', () async {
    Uri? launched;
    final result = await openSmsComposer(
      phone: '555-000-1111',
      body: 'Hey there',
      launch: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
        launched = uri;
        return true;
      },
    );
    expect(result.outcome, SmsLaunchOutcome.opened);
    expect(launched?.scheme, 'sms');
    expect(launched?.path, '5550001111');
    expect(launched?.queryParameters['body'], 'Hey there');
  });

  test('openSmsComposer copies when there is no phone', () async {
    ClipboardData? copied;
    final result = await openSmsComposer(
      phone: null,
      body: 'Hey there',
      setClipboard: (data) async {
        copied = data;
      },
    );
    expect(result.outcome, SmsLaunchOutcome.copiedNoPhone);
    expect(copied?.text, 'Hey there');
  });
}
