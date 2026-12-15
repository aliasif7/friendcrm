import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/theme/ember_theme.dart';
import 'package:friend_crm/widgets/ember_loader.dart';
import 'package:friend_crm/widgets/ember_mark.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrap(Widget child, {ThemeMode mode = ThemeMode.dark}) {
    return MaterialApp(
      theme: EmberTheme.light(),
      darkTheme: EmberTheme.dark(),
      themeMode: mode,
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('EmberMark spins an orbit ring like the splash', (tester) async {
    await tester.pumpWidget(wrap(const EmberMark(size: 48)));
    await tester.pump();

    expect(find.byType(EmberMark), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('EmberLoader shows mark and optional label', (tester) async {
    await tester.pumpWidget(
      wrap(const EmberLoader(size: 48, label: 'Gathering people…')),
    );
    await tester.pump();

    expect(find.byType(EmberMark), findsOneWidget);
    expect(find.text('Gathering people…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);

    // Breathe (~360ms) + mark spin both tick without throwing.
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('EmberSplashScreen is midnight mark-only (no wordmark)',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: EmberSplashScreen(),
      ),
    );
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, EmberColors.midnight);
    expect(find.text('Ember'), findsNothing);
    expect(find.byType(EmberMark), findsOneWidget);
    expect(find.byType(EmberLoader), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump(const Duration(milliseconds: 800));
  });
}
