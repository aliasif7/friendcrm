import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/theme/ember_theme.dart';
import 'package:friend_crm/widgets/life_updates_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('each saved update offers a delete action', (tester) async {
    final event = ReachOutEvent(
      id: 'update-1',
      contactId: 'c1',
      kind: 'life_update',
      contactedAt: DateTime.utc(2026, 12, 16),
      note: 'Started a new job at Stripe',
      updateType: 'new_job',
    );
    ReachOutEvent? deleted;

    await tester.pumpWidget(
      MaterialApp(
        theme: EmberTheme.dark(),
        home: Scaffold(
          body: LifeUpdatesSection(
            events: [event],
            onAdd: () {},
            onDelete: (value) => deleted = value,
          ),
        ),
      ),
    );

    expect(find.text('Started a new job at Stripe'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('delete-update-update-1')));
    await tester.pump();
    expect(deleted?.id, 'update-1');
  });
}
