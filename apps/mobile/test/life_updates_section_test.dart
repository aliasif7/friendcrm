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

  testWidgets('a picture update shows its description without an update type', (
    tester,
  ) async {
    final event = ReachOutEvent(
      id: 'update-photo',
      contactId: 'c1',
      kind: 'life_update',
      contactedAt: DateTime.utc(2026, 12, 18),
      note: 'Camping by a lake at dusk',
      updateType: 'other',
      imageData:
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: EmberTheme.dark(),
        home: Scaffold(
          body: LifeUpdatesSection(
            events: [event],
            onAdd: () {},
          ),
        ),
      ),
    );

    expect(find.text('Camping by a lake at dusk'), findsOneWidget);
    expect(find.textContaining('Something else'), findsNothing);
    expect(find.textContaining('Life update'), findsNothing);
  });
}
