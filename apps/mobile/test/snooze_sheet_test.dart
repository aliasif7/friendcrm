import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/widgets/snooze_sheet.dart';

void main() {
  test('snooze labels cover short defers and a full cadence', () {
    expect(snoozeLabel(1), 'tomorrow');
    expect(snoozeLabel(3), 'in three days');
    expect(snoozeLabel(7), 'next week');
    expect(snoozeLabel(30), 'in 30 days');
  });

  testWidgets('defer sheet offers the next cadence reminder', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showSnoozeSheet(context, cadenceDays: 30);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('Remind me later'));
    final option = tester.widget<Text>(find.text('Remind me tomorrow'));
    expect(title.style?.fontSize, greaterThan(option.style?.fontSize ?? 0));
    expect(find.text('Until the next reminder'), findsOneWidget);
    expect(find.text('Monthly · in 30 days'), findsOneWidget);

    await tester.tap(find.text('Until the next reminder'));
    await tester.pumpAndSettle();
    expect(picked, 30);
  });
}
