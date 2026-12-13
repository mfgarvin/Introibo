import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parishfinder/models/parish.dart';
import 'package:parishfinder/main.dart' show HomePage;
import 'package:parishfinder/pages/christmas_planner_page.dart';
import 'package:parishfinder/pages/filtered_parish_list_page.dart';
import 'package:parishfinder/pages/parish_detail_page.dart';
import 'package:parishfinder/services/parish_service.dart';
import 'package:parishfinder/utils/christmas.dart';
import 'package:parishfinder/utils/schedule_parser.dart';
import 'package:parishfinder/widgets/christmas_schedule_card.dart';
import 'package:parishfinder/widgets/mass_schedule_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_fonts.dart';

Map<String, dynamic> _m(String day, String start,
        {String? date,
        String? notes,
        String? language,
        bool cancelled = false}) =>
    {
      'day': day,
      'start': start,
      'mass_date': date,
      'language': language,
      'notes': notes,
      'cancelled': cancelled,
    };

Map<String, dynamic> _c(String day, String start, String end,
        {String? date, String? notes, bool cancelled = false}) =>
    {
      'day': day,
      'start': start,
      'end': end,
      'mass_date': date,
      'notes': notes,
      'cancelled': cancelled,
    };

Map<String, dynamic> _parishJson(List<Map<String, dynamic>> mass,
        {String id = 't1',
        String name = 'Saint Test Parish',
        String city = 'Lakewood',
        double lat = 41.48,
        double lon = -81.78,
        List<Map<String, dynamic>> confession = const []}) =>
    {
      'name': name,
      'parish_id': id,
      'address': '1 Main St',
      'city': city,
      'zip_code': '44107',
      'phone': '216-555-0100',
      'website': 'www.example.org',
      'latitude': lat,
      'longitude': lon,
      'bulletin_url': 'https://example.org/bulletin.pdf',
      'timestamp': '2026-12-12',
      'schedules': {
        'mass': mass,
        'confession': confession,
        'adoration': {'is_perpetual': false, 'times': []},
      },
    };

Parish _parish(List<Map<String, dynamic>> mass,
        {String id = 't1',
        String name = 'Saint Test Parish',
        String city = 'Lakewood',
        double lat = 41.48,
        double lon = -81.78,
        List<Map<String, dynamic>> confession = const []}) =>
    Parish.fromJson(_parishJson(mass,
        id: id,
        name: name,
        city: city,
        lat: lat,
        lon: lon,
        confession: confession));

ScheduleEntry _dated(String date, int hour, [int minute = 0]) {
  final d = DateTime.parse(date);
  return ScheduleEntry(
      dayOfWeek: d.weekday, hour: hour, minute: minute, date: d);
}

/// A full Christmas, 2026 (Dec 24 is a Thursday, Dec 25 a Friday), beside
/// a standing schedule with daily Mass at 8:30.
final _fullChristmas = [
  _m('sunday', '09:00'),
  _m('thursday', '08:30'),
  _m('friday', '08:30'),
  _m('thursday', '16:00', date: '2026-12-24', notes: "Children's Mass"),
  _m('thursday', '18:00', date: '2026-12-24', notes: 'Christmas Eve Mass'),
  _m('friday', '00:00', date: '2026-12-25', notes: 'Midnight Mass'),
  _m('friday', '08:30', date: '2026-12-25', notes: 'Christmas Day'),
  _m('friday', '10:30',
      date: '2026-12-25', notes: 'Misa en español', language: 'Spanish'),
];

void main() {
  group('which Masses are Christmas, and which service', () {
    test('Dec 24 counts from noon; Dec 24 morning is Advent', () {
      expect(isChristmasMass(_dated('2026-12-24', 11, 59)), isFalse);
      expect(isChristmasMass(_dated('2026-12-24', 12)), isTrue);
      expect(isChristmasMass(_dated('2026-12-25', 0)), isTrue);
      expect(isChristmasMass(_dated('2026-12-26', 9)), isFalse);
      expect(isChristmasMass(ScheduleEntry(dayOfWeek: 5, hour: 9, minute: 0)),
          isFalse,
          reason: 'a weekly Friday is never a Christmas Mass');
    });

    test('Midnight Mass starts at 9 pm and runs through the small hours', () {
      expect(
          christmasServiceOf(_dated('2026-12-24', 12)), ChristmasService.eve);
      expect(christmasServiceOf(_dated('2026-12-24', 20, 59)),
          ChristmasService.eve);
      expect(christmasServiceOf(_dated('2026-12-24', 21)),
          ChristmasService.midnight);
      expect(christmasServiceOf(_dated('2026-12-24', 22)),
          ChristmasService.midnight);
      expect(christmasServiceOf(_dated('2026-12-25', 0)),
          ChristmasService.midnight,
          reason: 'a 00:00 dated Dec 25 is the night of the 24th');
      expect(christmasServiceOf(_dated('2026-12-25', 3, 59)),
          ChristmasService.midnight);
      expect(christmasServiceOf(_dated('2026-12-25', 4)),
          ChristmasService.morning);
      expect(christmasServiceOf(_dated('2026-12-25', 12)),
          ChristmasService.morning);
    });
  });

  group('the season', () {
    test('First Sunday of Advent', () {
      expect(firstSundayOfAdvent(2026), DateTime(2026, 11, 29));
      expect(firstSundayOfAdvent(2025), DateTime(2025, 11, 30));
      expect(firstSundayOfAdvent(2027), DateTime(2027, 11, 28));
      // Dec 24 on a Sunday is itself the Fourth Sunday: Advent's shortest.
      expect(firstSundayOfAdvent(2023), DateTime(2023, 12, 3));
    });

    test('runs from Advent through the end of Christmas Day', () {
      expect(christmasSeasonYear(DateTime(2026, 11, 28, 23, 59)), isNull);
      expect(christmasSeasonYear(DateTime(2026, 11, 29)), 2026);
      expect(christmasSeasonYear(DateTime(2026, 12, 25, 23, 59)), 2026);
      expect(christmasSeasonYear(DateTime(2026, 12, 26)), isNull);
      expect(christmasSeasonYear(DateTime(2026, 7, 1)), isNull);
    });
  });

  group("Christmas Day's printed Masses replace the weekly ones", () {
    final parish = _parish(_fullChristmas);
    final weeklyFriday = parish.massTimes
        .firstWhere((e) => !e.isDated && e.dayOfWeek == DateTime.friday);
    final weeklyThursday = parish.massTimes
        .firstWhere((e) => !e.isDated && e.dayOfWeek == DateTime.thursday);

    test('the weekly Friday is off on Dec 25 and back the week after', () {
      expect(weeklyFriday.occursOn(DateTime(2026, 12, 25)), isFalse);
      expect(weeklyFriday.occursOn(DateTime(2026, 12, 18)), isTrue);
      expect(weeklyFriday.occursOn(DateTime(2027, 1, 1)), isTrue);
      expect(weeklyFriday.nextOccurrence(DateTime(2026, 12, 24, 20)),
          DateTime(2027, 1, 1, 8, 30));
    });

    test('Christmas Eve morning keeps its daily Mass', () {
      expect(weeklyThursday.occursOn(DateTime(2026, 12, 24)), isTrue);
    });

    test("the parish's next Mass on Christmas morning is a Christmas Mass", () {
      final next = ScheduleParser.findNextOccurrence(
          parish.massTimes, DateTime(2026, 12, 25, 7), false);
      expect(next?.date, DateTime(2026, 12, 25));
      expect(next?.hour, 8);
      // …and after the last one, not the weekly 8:30 that isn't happening.
      final after = ScheduleParser.findNextOccurrence(
          parish.massTimes, DateTime(2026, 12, 25, 11), false);
      expect(after?.date, isNull);
      expect(after?.dayOfWeek, DateTime.sunday);
    });

    test('a lone Midnight Mass says nothing about the morning', () {
      final p = _parish([
        _m('friday', '08:30'),
        _m('friday', '00:00', date: '2026-12-25', notes: 'Midnight Mass'),
      ]);
      final weekly = p.massTimes.firstWhere((e) => !e.isDated);
      expect(weekly.occursOn(DateTime(2026, 12, 25)), isTrue);
    });

    test('a parish with no Christmas Masses is untouched', () {
      final p = _parish([_m('friday', '08:30')]);
      expect(p.massTimes.single.displacedOn, isNull);
      expect(p.massTimes.single.occursOn(DateTime(2026, 12, 25)), isTrue);
    });
  });

  group('christmasMasses / grouping / notes', () {
    test('this year only, in order, cancelled left out', () {
      final p = _parish([
        ..._fullChristmas,
        _m('thursday', '20:00',
            date: '2026-12-24', notes: 'Christmas Eve', cancelled: true),
        _m('wednesday', '10:00', date: '2025-12-25'),
      ]);
      final masses = christmasMasses(p, 2026);
      expect(masses.map(christmasTimeLabel).toList(),
          ['4:00 PM', '6:00 PM', 'Midnight', '8:30 AM', '10:30 AM']);
      final groups = groupByChristmasService(masses);
      expect(groups.keys.toList(), ChristmasService.values);
      expect(groups[ChristmasService.midnight]!.single.hour, 0);
    });

    test('the occasion is the heading; only something more is a note', () {
      ScheduleEntry withNote(String n) => ScheduleEntry(
          dayOfWeek: 4,
          hour: 16,
          minute: 0,
          date: DateTime(2026, 12, 24),
          note: n);
      expect(christmasNote(withNote('Christmas Eve Mass')), isNull);
      expect(christmasNote(withNote('Christmas Day (Mass at Dawn)')), isNull);
      expect(christmasNote(withNote('Midnight Mass')), isNull);
      expect(christmasNote(withNote('Vigil Mass of the Nativity')), isNull);
      expect(christmasNote(withNote("Children's Mass")), "Children's Mass");
      expect(christmasNote(withNote('Carols begin at 11:30')),
          'Carols begin at 11:30');
    });

    test('parishes are counted, not records', () {
      final a = _parish(_fullChristmas, id: 'same');
      final b = _parish(_fullChristmas, id: 'same', name: 'Second site');
      final c = _parish(_fullChristmas, id: 'other');
      final d = _parish([_m('sunday', '09:00')], id: 'quiet');
      expect(parishesWithChristmasMasses([a, b, c, d], 2026), 2);
    });
  });

  group('the planner', () {
    const here = LatLng(41.48, -81.78);
    final near = _parish(_fullChristmas, id: 'near', name: 'Near', lat: 41.49);
    final nearer = _parish([
      _m('thursday', '17:00', date: '2026-12-24'),
    ], id: 'nearer', name: 'Nearer', lat: 41.481);
    final quiet = _parish([_m('sunday', '10:00')], id: 'quiet', lat: 41.47);
    final far = _parish(_fullChristmas, id: 'far', name: 'Far', lat: 41.08);

    test('nearest first, in reach only, with the unposted counted', () {
      final r = christmasHits(
          parishes: [near, nearer, quiet, far],
          service: ChristmasService.eve,
          year: 2026,
          origin: here,
          radiusMiles: 10);
      expect(r.hits.map((h) => h.parish.name).toList(), ['Nearer', 'Near']);
      expect(r.hits.last.masses.length, 2, reason: 'all of its Eve Masses');
      expect(r.notPosted, 1);
    });

    test('a parish that posted, but not for this service, is not "unposted"',
        () {
      final r = christmasHits(
          parishes: [near, nearer],
          service: ChristmasService.midnight,
          year: 2026,
          origin: here,
          radiusMiles: 10);
      expect(r.hits.map((h) => h.parish.name).toList(), ['Near']);
      expect(r.notPosted, 0);
    });
  });

  group('Advent confessions', () {
    final parish = _parish(_fullChristmas, confession: [
      _c('saturday', '15:00', '16:00'),
      _c('wednesday', '17:30', '18:25',
          notes: 'Advent schedule (Dec 2, 9, 16, 23)'),
      _c('monday', '18:30', '20:00',
          notes: 'Advent Evening Prayer and Confessions', cancelled: true),
      _c('wednesday', '19:00', '21:00',
          date: '2026-12-16', notes: 'Communal Penance Service'),
      _c('tuesday', '19:00', '20:00', date: '2026-12-01'),
      _c('saturday', '10:00', '12:00', date: '2026-12-19'),
      _c('saturday', '10:00', '12:00',
          date: '2026-12-26', notes: 'Christmas Octave'),
      _c('friday', '19:00', '20:00', date: '2026-12-18', cancelled: true),
    ]);

    test('seasonal weekly slots, then dated ones from today to Dec 24', () {
      final got = adventConfessions(parish, 2026, DateTime(2026, 12, 12, 10));
      expect(got.map(adventConfessionDayLabel).toList(), [
        'Mondays',
        'Wednesdays',
        'Wed, Dec 16',
        'Sat, Dec 19',
      ]);
      // The plain Saturday is the regular schedule, already in the
      // Confession card; Dec 1 is past, Dec 26 isn't Advent, and a cancelled
      // one-off isn't happening.
    });

    test('a weekly Advent slot is listed even in a week it is cancelled', () {
      final got = adventConfessions(parish, 2026, DateTime(2026, 12, 12));
      expect(got.first.cancelled, isTrue);
      expect(got.first.note, contains('Advent Evening Prayer'));
    });

    test('a dated confession occurs only on its date', () {
      final penance = parish.confTimes.firstWhere((e) => e.isDated);
      expect(penance.occursOn(DateTime(2026, 12, 16)), isTrue);
      expect(penance.occursOn(DateTime(2026, 12, 23)), isFalse,
          reason: 'mass_date travels on confession entries too');
    });

    test('nothing once Advent is over', () {
      expect(adventConfessions(parish, 2026, DateTime(2026, 12, 25)), isEmpty);
    });
  });

  group('the Mass card leaves Christmas to the Christmas card', () {
    testWidgets('no Christmas Masses in its upcoming list', (tester) async {
      final p = _parish([
        ..._fullChristmas,
        _m('tuesday', '19:00',
            date: '2026-12-08', notes: 'Immaculate Conception'),
      ]);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MassScheduleCard(
              icon: const Icon(Icons.access_time),
              title: 'Mass Times',
              items: p.massTimes,
              emptyMessage: 'none',
              color: Colors.red,
              cardColor: Colors.white,
              textColor: Colors.black,
              subtextColor: Colors.black54,
              isDark: false,
              // Inside the 21-day window for Dec 8 and Christmas alike, so
              // only the exclusion can keep Christmas out.
              now: DateTime(2026, 12, 7),
            ),
          ),
        ),
      ));
      expect(find.textContaining('Immaculate Conception'), findsOneWidget);
      expect(find.textContaining("Children's Mass"), findsNothing);
      expect(find.textContaining('Midnight'), findsNothing);
    });
  });

  group('on screen', () {
    setUpAll(loadAppFonts);
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      christmasClock = () => DateTime(2026, 12, 12, 10);
    });
    tearDown(() => christmasClock = DateTime.now);

    void phone(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Widget scaled(double scale, Widget child) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        );

    Widget page(double scale, Widget child) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: child,
          ),
        );

    Future<void> scrollThrough(WidgetTester tester, Finder scrollable) async {
      for (var i = 0; i < 10; i++) {
        await tester.drag(scrollable, const Offset(0, -400));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }

    final withConfessions = _parish(_fullChristmas, confession: [
      _c('wednesday', '17:30', '18:25',
          notes: 'Advent schedule (Dec 2, 9, 16, 23)'),
      _c('wednesday', '19:00', '21:00',
          date: '2026-12-16',
          notes: 'Communal Penance Service at St. John Nepomucene'),
    ]);

    ChristmasPlannerPage planner(
            {List<Parish>? parishes,
            LatLng? at = const LatLng(41.48, -81.78)}) =>
        ChristmasPlannerPage(
          parishes: parishes ??
              [
                _parish(_fullChristmas,
                    id: 'a', name: 'The Shrine Church of Saint Stanislaus'),
                _parish([_m('sunday', '09:00')], id: 'b'),
                _parish(_fullChristmas,
                    id: 'far', name: 'Far Parish', city: 'Akron', lat: 41.08),
              ],
          userLocation: at,
          year: 2026,
        );

    for (final scale in [1.0, 2.0]) {
      testWidgets('Christmas Schedule card at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(scaled(
            scale,
            ChristmasScheduleCard(
              masses: christmasMasses(withConfessions, 2026),
              confessions: adventConfessions(
                  withConfessions, 2026, DateTime(2026, 12, 12)),
              year: 2026,
              accent: Colors.brown,
              confessionAccent: Colors.purple,
              cardColor: Colors.white,
              textColor: Colors.black87,
              subtextColor: Colors.black54,
              isDark: false,
            )));
        expect(tester.takeException(), isNull);
        expect(find.text('Christmas Schedule'), findsOneWidget);
        expect(find.text('CHRISTMAS EVE · THU, DEC 24'), findsOneWidget);
        expect(find.text('MIDNIGHT MASS'), findsOneWidget);
        expect(find.text('CHRISTMAS MORNING · FRI, DEC 25'), findsOneWidget);
        expect(find.text('Midnight'), findsOneWidget);
        expect(find.text("Children's Mass"), findsOneWidget);
        expect(find.text('Christmas Eve Mass'), findsNothing);
        expect(find.text('ES'), findsOneWidget);
        expect(find.text('ADVENT CONFESSIONS'), findsOneWidget);
        expect(find.text('Wednesdays · 5:30 – 6:25 PM'), findsOneWidget);
        expect(find.text('Wed, Dec 16 · 7:00 – 9:00 PM'), findsOneWidget);
        expect(find.text('Communal Penance Service at St. John Nepomucene'),
            findsOneWidget);
      });

      testWidgets('Christmas Schedule, nothing posted, at ${scale}x',
          (tester) async {
        phone(tester);
        await tester.pumpWidget(scaled(
            scale,
            ChristmasScheduleCard(
              masses: const [],
              year: 2026,
              accent: Colors.brown,
              confessionAccent: Colors.purple,
              cardColor: Colors.white,
              textColor: Colors.black87,
              subtextColor: Colors.black54,
              isDark: false,
              onOpenBulletin: () {},
            )));
        expect(tester.takeException(), isNull);
        expect(find.textContaining("aren't posted yet"), findsOneWidget);
        expect(find.textContaining('bulletin →'), findsOneWidget);
        expect(find.textContaining('No extra Advent times'), findsOneWidget);
      });

      testWidgets('planner page at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(page(scale, planner()));
        expect(tester.takeException(), isNull);
        expect(find.text('Christmas Eve'), findsOneWidget);
        expect(find.text('Midnight Mass'), findsOneWidget);
        expect(find.text('Christmas Morning'), findsOneWidget);
        expect(find.text('Thu, Dec 24'), findsNothing,
            reason: 'the names say when; no dates or times under them');
        expect(find.text('Near you'), findsOneWidget);
        await scrollThrough(tester, find.byType(Scrollable).first);
        expect(
            find.text('The Shrine Church of Saint Stanislaus',
                skipOffstage: false),
            findsOneWidget);
      });

      testWidgets('parish page in Advent at ${scale}x', (tester) async {
        phone(tester);
        await tester
            .pumpWidget(page(scale, ParishDetailPage(parish: withConfessions)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await scrollThrough(tester, find.byType(CustomScrollView));
        expect(find.text('ADVENT CONFESSIONS', skipOffstage: false),
            findsOneWidget);
      });
    }

    group('the planner page', () {
      testWidgets('each Mass shows its own parishes', (tester) async {
        phone(tester);
        await tester.pumpWidget(page(1, planner()));
        // Eve: the Shrine (4:00, 6:00); the far parish is out of reach.
        expect(find.text('1 parish'), findsNothing,
            reason: 'the buttons are just the three names');
        expect(find.text('4:00 PM'), findsOneWidget);
        // Notes are the parish page's job; the planner lists times only.
        expect(find.textContaining("Children's Mass"), findsNothing);
        expect(find.text('Midnight'), findsNothing);
        expect(find.text('Far Parish'), findsNothing);
        expect(find.textContaining("1 parish within 10 mi hasn't posted"),
            findsOneWidget);

        await tester.tap(find.text('Midnight Mass'));
        await tester.pump();
        expect(find.text('Midnight'), findsOneWidget);
        expect(find.text('4:00 PM'), findsNothing);
        expect(find.text("Children's Mass"), findsNothing);
      });

      testWidgets('on Christmas Day, only Christmas Morning', (tester) async {
        christmasClock = () => DateTime(2026, 12, 25, 11);
        phone(tester);
        await tester.pumpWidget(page(1, planner()));
        expect(find.text('Christmas Eve'), findsNothing);
        expect(find.text('Midnight Mass'), findsNothing);
        expect(find.text('WHICH MASS'), findsNothing);
        expect(find.text('Christmas Morning'), findsOneWidget);
        expect(find.text('8:30 AM'), findsOneWidget,
            reason: 'Masses already past stay listed');
      });

      testWidgets('late on Christmas Eve, all three, on Midnight Mass',
          (tester) async {
        christmasClock = () => DateTime(2026, 12, 24, 22);
        phone(tester);
        await tester.pumpWidget(page(1, planner()));
        expect(find.text('Christmas Eve'), findsOneWidget);
        expect(find.text('Midnight'), findsOneWidget);
      });

      testWidgets('farther away widens the search', (tester) async {
        phone(tester);
        tester.view.physicalSize = const Size(360, 1400);
        await tester.pumpWidget(page(1, planner()));
        final more = find.text('Show parishes farther away');
        expect(more, findsOneWidget);
        await tester.tap(more);
        await tester.pump();
        expect(find.text('Far Parish'), findsOneWidget);
        expect(find.text('28 mi'), findsOneWidget);
        expect(more, findsNothing, reason: 'nothing farther left to show');
      });

      testWidgets('no fix: asks for a place, and the picker gives one',
          (tester) async {
        phone(tester);
        await tester.pumpWidget(page(1, planner(at: null)));
        expect(
            find.textContaining('Choose a city or ZIP to see'), findsOneWidget);

        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        expect(find.text('Near me'), findsNothing,
            reason: 'no fix, so no "near me"');
        await tester.enterText(find.byType(TextField), 'akr');
        await tester.pump();
        await tester.tap(find.text('Akron'));
        await tester.pumpAndSettle();
        expect(find.text('Akron'), findsWidgets);
        expect(find.text('Far Parish'), findsOneWidget);
        expect(
            find.textContaining('Choose a city or ZIP to see'), findsNothing);
      });

      testWidgets('a ZIP, and back to near me', (tester) async {
        phone(tester);
        await tester.pumpWidget(page(1, planner()));
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '44107');
        await tester.pump();
        await tester.tap(find.text('ZIP 44107'));
        await tester.pumpAndSettle();
        expect(find.text('ZIP 44107'), findsOneWidget);

        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Near me'));
        await tester.pumpAndSettle();
        expect(find.text('Near you'), findsOneWidget);
      });

      testWidgets('a parish opens on its Christmas Schedule', (tester) async {
        phone(tester);
        await tester.pumpWidget(page(1, planner()));
        await tester.tap(find.text('The Shrine Church of Saint Stanislaus'));
        await tester.pumpAndSettle();
        expect(find.byType(ParishDetailPage), findsOneWidget);
        // Scrolled to it: the card's own title is on screen.
        expect(find.text('Christmas Schedule').hitTestable(), findsWidgets);
        expect(find.text('CHRISTMAS EVE · THU, DEC 24').hitTestable(),
            findsOneWidget);
        // Let the highlight pulse finish.
        await tester.pump(const Duration(seconds: 3));
      });
    });

    group('the parish page', () {
      testWidgets('a link under the banner leads down to the card',
          (tester) async {
        phone(tester);
        await tester
            .pumpWidget(page(1, ParishDetailPage(parish: withConfessions)));
        await tester.pump();
        final link = find.byType(ChristmasScheduleLink);
        expect(link, findsOneWidget);
        expect(find.textContaining('5 Masses posted'), findsOneWidget);
        expect(find.text('ADVENT CONFESSIONS').hitTestable(), findsNothing,
            reason: 'the card starts well below the fold');
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.text('CHRISTMAS EVE · THU, DEC 24').hitTestable(),
            findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('"not posted yet" when the parish has nothing',
          (tester) async {
        phone(tester);
        await tester.pumpWidget(page(
            1, ParishDetailPage(parish: _parish([_m('sunday', '09:00')]))));
        await tester.pump();
        expect(find.textContaining('Not posted yet'), findsOneWidget);
      });

      testWidgets('none of it out of season', (tester) async {
        christmasClock = () => DateTime(2026, 10, 1);
        phone(tester);
        await tester.pumpWidget(
            MaterialApp(home: ParishDetailPage(parish: withConfessions)));
        await tester.pump();
        expect(find.byType(ChristmasScheduleLink), findsNothing);
        expect(find.byType(ChristmasScheduleCard, skipOffstage: false),
            findsNothing);
      });
    });

    group('Home', () {
      /// Twelve parishes with Christmas Masses — past the threshold — or
      /// [posted] of them.
      Future<void> home(WidgetTester tester, double scale,
          {int posted = 12}) async {
        final parishes = [
          for (var i = 0; i < 12; i++)
            _parishJson(i < posted ? _fullChristmas : [_m('sunday', '09:00')],
                id: 'p$i', name: 'Parish $i', lat: 41.48 + i * 0.01),
        ];
        SharedPreferences.setMockInitialValues(
            {'cached_parishes_json': jsonEncode(parishes)});
        parishService.resetForTest();
        phone(tester);
        await tester.pumpWidget(page(scale, const HomePage()));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }

      double top(WidgetTester tester, String label) =>
          tester.getTopLeft(find.text(label)).dy;

      testWidgets('four across at 1x', (tester) async {
        await home(tester, 1);
        expect(tester.takeException(), isNull);
        expect(find.text('Christmas'), findsOneWidget);
        expect(top(tester, 'Christmas'), top(tester, 'Mass Times'));
      });

      testWidgets('two rows of two when a quarter is too narrow',
          (tester) async {
        await home(tester, 1.3);
        expect(tester.takeException(), isNull);
        expect(top(tester, 'Confession'), top(tester, 'Mass Times'));
        expect(top(tester, 'Christmas'), top(tester, 'Adoration'));
        expect(
            top(tester, 'Christmas'), greaterThan(top(tester, 'Mass Times')));
      });

      testWidgets('stacked at 2x', (tester) async {
        await home(tester, 2);
        expect(tester.takeException(), isNull);
        expect(top(tester, 'Christmas'), greaterThan(top(tester, 'Adoration')));
      });

      testWidgets('opens the planner', (tester) async {
        await home(tester, 1);
        await tester.tap(find.text('Christmas'));
        await tester.pumpAndSettle();
        expect(find.byType(ChristmasPlannerPage), findsOneWidget);
      });

      testWidgets('"Merry Christmas!" opens the planner', (tester) async {
        christmasClock = () => DateTime(2026, 12, 24, 10);
        await home(tester, 1);
        expect(find.text('Find a Christmas Mass!'), findsOneWidget);
        await tester.tap(find.text('Merry Christmas!'));
        await tester.pumpAndSettle();
        expect(find.byType(ChristmasPlannerPage), findsOneWidget);
      });

      testWidgets('"Merry Christmas!" falls back to the Mass list',
          (tester) async {
        christmasClock = () => DateTime(2026, 12, 24, 10);
        await home(tester, 1, posted: 9);
        await tester.tap(find.text('Merry Christmas!'));
        await tester.pumpAndSettle();
        expect(find.byType(ChristmasPlannerPage), findsNothing);
        expect(find.byType(FilteredParishListPage), findsOneWidget);
      });

      testWidgets('not until ten parishes have posted', (tester) async {
        await home(tester, 1, posted: 9);
        expect(find.text('Christmas'), findsNothing);
        expect(top(tester, 'Adoration'), top(tester, 'Mass Times'));
      });

      testWidgets('not out of season', (tester) async {
        christmasClock = () => DateTime(2026, 10, 1);
        await home(tester, 1);
        expect(find.text('Christmas'), findsNothing);
      });
    });
  });
}
