import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/theme/ember_theme.dart';
import 'package:friend_crm/widgets/contact_facts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('contact facts use labeled groups instead of unlabeled pills', (
    tester,
  ) async {
    final contact = Contact.fromJson({
      'id': '00000000-0000-0000-0000-000000000021',
      'name': 'Zak',
      'warmth': 'warm',
      'homeBucket': 'upcoming',
      'cadenceDays': 7,
      'preferredChannel': 'text',
      'instagramHandle': 'zakoboi',
      'linkedinUrl': 'https://www.linkedin.com/in/zak',
      'lastContactedAt': '2026-12-17T15:00:00.000Z',
      'nextDueAt': '2026-12-23T15:00:00.000Z',
      'createdAt': '2026-12-07T00:00:00.000Z',
      'updatedAt': '2026-12-07T00:00:00.000Z',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: EmberTheme.dark(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ContactFacts(contact: contact),
          ),
        ),
      ),
    );

    expect(find.text('Stay in touch'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Warm'), findsOneWidget);
    expect(find.text('Last talked'), findsOneWidget);
    expect(find.text('Dec 17, 2026'), findsOneWidget);
    expect(find.text('Next reminder'), findsOneWidget);
    expect(find.text('Remind me'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Say hi by'), findsNothing);
    expect(find.text('Text'), findsNothing);
    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('Instagram'), findsNothing);
    expect(find.text('@zakoboi'), findsOneWidget);
    expect(find.byType(FaIcon), findsNWidgets(2));
    expect(find.text('LinkedIn'), findsOneWidget);
    expect(find.text('Hello coming up'), findsNothing);
    expect(find.text('Last hello'), findsNothing);
    expect(find.text('Next hello'), findsNothing);
    expect(find.text('Coming up'), findsNothing);
    expect(find.text('Every 7 days'), findsNothing);
    expect(find.text('text'), findsNothing);
  });
}
