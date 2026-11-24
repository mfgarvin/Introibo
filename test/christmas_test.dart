import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parishfinder/models/parish.dart';
import 'package:parishfinder/pages/parish_detail_page.dart';
import 'package:parishfinder/utils/christmas.dart';
import 'package:parishfinder/utils/schedule_parser.dart';
import 'package:parishfinder/widgets/christmas_plan_card.dart';
import 'package:parishfinder/widgets/christmas_schedule_card.dart';
import 'package:parishfinder/widgets/mass_schedule_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_fonts.dart';

Map<String, dynamic> _m(String day, String start,
        {String? date, String? notes, String? language, bool cancelled = false}) =>
    {
      'day': day,
      'start': start,
      'mass_date': date,
      'language': language,
      'notes': notes,
      'cancelled': cancelled,
    };

Parish _parish(List<Map<String, dynamic>> mass,
        {String id = 't1',
        String name = 'Saint Test Parish',
        double lat = 41.48,
        double lon = -81.78}) =>
    Parish.fromJson({
      'name': name,
      'parish_id': id,
      'address': '1 Main St',
      'city': 'Lakewood',
      'zip_code': '44107',
      'phone': '216-555-0100',
      'website': 'www.example.org',
      'latitude': lat,
      'longitude': lon,
      'bulletin_url': 'https://example.org/bulletin.pdf',
      'timestamp': '2026-12-12',
      'schedules': {
        'mass': mass,
        'confession': [],
        'adoration': {'is_perpetual': false, 'times': []},
      },
    });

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
      expect(
          isChristmasMass(ScheduleEntry(dayOfWeek: 5, hour: 9, minute: 0)),
          isFalse,
          reason: 'a weekly Friday is never a Christmas Mass');
    });

    test('Midnight Mass is Christmas night, not Christmas Day', () {
      expect(christmasServiceOf(_dated('2026-12-24', 21, 59)),
          ChristmasService.eve);
      expect(christmasServiceOf(_dated('2026-12-24', 22)),
          ChristmasService.night);
      expect(christmasServiceOf(_dated('2026-12-25', 0)),
          ChristmasService.night);
      expect(christmasServiceOf(_dated('2026-12-25', 3, 59)),
          ChristmasService.night);
      expect(christmasServiceOf(_dated('2026-12-25', 4)),
          ChristmasService.day);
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

    test("the parish's next Mass on Christmas morning is a Christmas Mass",
        () {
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
      expect(groups[ChristmasService.night]!.single.hour, 0);
    });

    test('the occasion is the heading; only something more is a note', () {
      ScheduleEntry withNote(String n) => ScheduleEntry(
          dayOfWeek: 4, hour: 16, minute: 0, date: DateTime(2026, 12, 24),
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
          service: ChristmasService.night,
          year: 2026,
          origin: here,
          radiusMiles: 10);
      expect(r.hits.map((h) => h.parish.name).toList(), ['Near']);
      expect(r.notPosted, 0);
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

  group('fits the screen', () {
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

    for (final scale in [1.0, 2.0]) {
      testWidgets('Christmas card at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(scaled(
            scale,
            ChristmasScheduleCard(
              masses: christmasMasses(_parish(_fullChristmas), 2026),
              year: 2026,
              accent: Colors.brown,
              cardColor: Colors.white,
              textColor: Colors.black87,
              subtextColor: Colors.black54,
              isDark: false,
            )));
        expect(tester.takeException(), isNull);
        expect(find.text('CHRISTMAS EVE · THU, DEC 24'), findsOneWidget);
        expect(find.text('CHRISTMAS NIGHT'), findsOneWidget);
        expect(find.text('Midnight'), findsOneWidget);
        expect(find.text("Children's Mass"), findsOneWidget);
        expect(find.text('Christmas Eve Mass'), findsNothing);
        expect(find.text('ES'), findsOneWidget);
      });

      testWidgets('Christmas card, not posted, at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(scaled(
            scale,
            ChristmasScheduleCard(
              masses: const [],
              year: 2026,
              accent: Colors.brown,
              cardColor: Colors.white,
              textColor: Colors.black87,
              subtextColor: Colors.black54,
              isDark: false,
              onOpenBulletin: () {},
            )));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Not posted yet'), findsOneWidget);
        expect(find.textContaining('bulletin →'), findsOneWidget);
      });

      testWidgets('planner at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(scaled(
            scale,
            ChristmasPlanCard(
              parishes: [
                _parish(_fullChristmas,
                    id: 'a', name: 'The Shrine Church of Saint Stanislaus'),
                _parish([_m('sunday', '09:00')], id: 'b'),
              ],
              userLocation: const LatLng(41.48, -81.78),
              year: 2026,
              onOpenParish: (_) {},
            )));
        expect(tester.takeException(), isNull);
        expect(find.text('The Shrine Church of Saint Stanislaus'),
            findsOneWidget);
        expect(find.textContaining("1 parish nearby hasn't posted"),
            findsOneWidget);
      });

      testWidgets('parish page in Advent at ${scale}x', (tester) async {
        phone(tester);
        await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: ParishDetailPage(parish: _parish(_fullChristmas)),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 10; i++) {
          await tester.drag(
              find.byType(CustomScrollView), const Offset(0, -400));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        expect(find.text('Christmas Masses', skipOffstage: false),
            findsOneWidget);
      });
    }

    testWidgets('no Christmas card out of season', (tester) async {
      christmasClock = () => DateTime(2026, 10, 1);
      phone(tester);
      await tester.pumpWidget(
          MaterialApp(home: ParishDetailPage(parish: _parish(_fullChristmas))));
      await tester.pump();
      expect(find.text('Christmas Masses', skipOffstage: false), findsNothing);
    });
  });
}
