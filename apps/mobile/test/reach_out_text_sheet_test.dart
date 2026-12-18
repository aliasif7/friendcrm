import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/models/contact.dart';
import 'package:friend_crm/services/reach_out_texts.dart';
import 'package:friend_crm/theme/ember_theme.dart';
import 'package:friend_crm/widgets/reach_out_text_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('suggestion rows share one look and the message field is easy to see', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 18);
    final contact = Contact(
      id: 'c1',
      name: 'Aeshnah',
      phone: '555-0100',
      warmth: 'due',
      createdAt: now,
      updatedAt: now,
    );
    const options = [
      ReachOutTextOption(
        id: 'been_a_minute',
        label: 'Been a minute',
        body: 'Hey Aeshnah, it\'s been a minute. How have you been?',
      ),
      ReachOutTextOption(
        id: 'other_saw',
        label: 'Your update',
        body:
            'Hey Aeshnah! I saw you broke your nail and then fixed it. Would love to hear more.',
      ),
      ReachOutTextOption(
        id: 'other_catchup',
        label: 'Ask about it',
        body:
            'Hey Aeshnah, I saw you broke your nail and then fixed it. Catch up soon?',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: EmberTheme.dark(),
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  showReachOutTextSheet(
                    context,
                    contact: contact,
                    options: options,
                    title: 'Text about their something else',
                    subtitle: 'Based on: Broke her nail and then fixed it',
                  );
                },
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final theme = EmberTheme.dark();
    final rowColors = <Color?>[];
    for (final option in options) {
      final material = tester.widget<Material>(
        find.byKey(ValueKey('reach-out-option-${option.id}')),
      );
      rowColors.add(material.color);
    }
    expect(rowColors.toSet(), {theme.colorScheme.surfaceContainerHighest});
    expect(rowColors, isNot(contains(theme.colorScheme.primaryContainer)));

    expect(find.text('Your message'), findsOneWidget);

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('reach-out-message-field')),
    );
    expect(field.decoration?.hintText, 'Edit this text, or write your own');
    expect(field.decoration?.fillColor, theme.scaffoldBackgroundColor);
    expect(
      field.decoration?.fillColor,
      isNot(theme.bottomSheetTheme.backgroundColor),
    );

    await tester.tap(find.byKey(const ValueKey('reach-out-option-other_saw')));
    await tester.pump();
    expect(
      find.text(
        'Hey Aeshnah! I saw you broke your nail and then fixed it. Would love to hear more.',
      ),
      findsWidgets,
    );
  });
}
