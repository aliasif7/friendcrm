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

  test(
    'buildReachOutTexts returns two or three casual options with the name',
    () {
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
    },
  );

  test('never-contacted people get a reconnect opener', () {
    final options = buildReachOutTexts(
      _contact(warmth: 'never', homeBucket: 'overdue', lastContactedAt: null),
    );
    expect(options.first.id, 'reconnect');
    expect(options.first.body.toLowerCase(), contains('meaning to say hi'));
  });

  test('saved labels are not pasted into a text', () {
    final options = buildReachOutTexts(
      _contact(
        name: 'Zahra Rehman',
        howYouKnowThem: 'From your phone',
        notes: 'college',
        warmth: 'never',
        homeBucket: 'overdue',
        lastContactedAt: null,
      ),
    );
    expect(options, isNotEmpty);
    for (final option in options) {
      expect(option.body.toLowerCase(), isNot(contains('from your phone')));
      expect(option.body.toLowerCase(), isNot(contains('college')));
      expect(option.body.toLowerCase(), isNot(contains('still smiling')));
    }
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

  test('buildSmsUri encodes spaces as %20 and keeps apostrophes', () {
    const body =
        "Hey Aeshnah, sorry to hear you broke your nail. Let's catch up soon?";
    final uri = buildSmsUri(phone: '+15551234567', body: body);
    expect(uri.query, contains('Hey%20Aeshnah'));
    expect(uri.query, contains("Let's"));
    expect(uri.query.contains('+'), isFalse);
    expect(uri.queryParameters['body'], body);
    expect(uri.queryParameters['body']!.contains(' '), isTrue);
    expect(uri.queryParameters['body']!.contains('+'), isFalse);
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

  test(
    'openSmsComposer launches a body with spaces and no plus signs',
    () async {
      Uri? launched;
      const body =
          "Hey Aeshnah, sorry to hear you broke your nail. Let's catch up soon?";
      final result = await openSmsComposer(
        phone: '555-000-1111',
        body: body,
        launch: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
          launched = uri;
          return true;
        },
      );
      expect(result.outcome, SmsLaunchOutcome.opened);
      expect(launched, isNotNull);
      final launchedBody = launched!.queryParameters['body']!;
      expect(launchedBody, body);
      expect(launchedBody.contains(' '), isTrue);
      expect(launchedBody.contains('+'), isFalse);
      expect(launched!.query.contains('+'), isFalse);
      expect(launched!.toString(), contains('%20'));
    },
  );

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
