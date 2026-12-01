import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parishfinder/widgets/today_hero_card.dart';

import 'support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  HeroIntent? picked;

  Future<void> pump(WidgetTester tester, DateTime now,
      {double scale = 1}) async {
    picked = null;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: TodayHeroCard(
              now: now,
              isDark: false,
              accentColor: const Color(0xFF8C1F1F),
              onSelect: (intent) => picked = intent,
            ),
          ),
        ),
      ),
    ));
  }

  group('holiday greetings', () {
    testWidgets('Christmas Eve, all day, whatever the hour', (tester) async {
      for (final hour in [7, 15, 23]) {
        await pump(tester, DateTime(2026, 12, 24, hour));
        expect(find.text('CHRISTMAS EVE'), findsOneWidget);
        expect(find.text('Merry Christmas!'), findsOneWidget);
        expect(find.text('Find a Christmas Mass!'), findsOneWidget);
      }
      await tester.tap(find.text('Merry Christmas!'));
      expect(picked, HeroIntent.christmas);
    });

    testWidgets('Christmas Day', (tester) async {
      await pump(tester, DateTime(2026, 12, 25, 9));
      expect(find.text('CHRISTMAS DAY'), findsOneWidget);
      expect(find.text('Merry Christmas!'), findsOneWidget);
    });

    testWidgets("New Year's Eve and New Year's Day", (tester) async {
      await pump(tester, DateTime(2026, 12, 31, 18));
      expect(find.text("NEW YEAR'S EVE"), findsOneWidget);
      expect(find.text('Happy New Year!'), findsOneWidget);
      expect(
          find.text('Start the year off properly with Mass'), findsOneWidget);
      await tester.tap(find.text('Happy New Year!'));
      expect(picked, HeroIntent.mass);

      await pump(tester, DateTime(2027, 1, 1, 8));
      expect(find.text("NEW YEAR'S DAY"), findsOneWidget);
      expect(find.text('Happy New Year!'), findsOneWidget);
    });

    testWidgets('the days around them are ordinary', (tester) async {
      // Dec 23 2026 is a Wednesday, Dec 26 a Saturday, Jan 2 2027 a Saturday.
      await pump(tester, DateTime(2026, 12, 23, 20));
      expect(find.text('A quiet hour of adoration'), findsOneWidget);
      await pump(tester, DateTime(2026, 12, 26, 9));
      expect(find.text('Confessions this morning'), findsOneWidget);
      await pump(tester, DateTime(2027, 1, 2, 16));
      expect(find.text('Vigil Mass tonight'), findsOneWidget);
      expect(find.text('Merry Christmas!'), findsNothing);
      expect(find.text('Happy New Year!'), findsNothing);
    });

    testWidgets('fits at 2x', (tester) async {
      await pump(tester, DateTime(2026, 12, 24, 10), scale: 2);
      expect(tester.takeException(), isNull);
      await pump(tester, DateTime(2027, 1, 1, 10), scale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
