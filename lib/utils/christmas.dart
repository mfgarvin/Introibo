import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:latlong2/latlong.dart';

import '../models/parish.dart';
import 'plan_place.dart';
import 'schedule_parser.dart';

/// Christmas, as the app plans for it.
///
/// A parish's Christmas schedule is the dated Masses the scraper reads from
/// its Advent bulletins (`mass_date` on Dec 24/25). They get their own card on
/// the parish page and their own planner on Home, rather than sitting in the
/// Mass card's 21-day "upcoming" list among everything else.
///
/// The scraper keeps these for us (bulletin-v2 v2.5.42): a dated Mass survives
/// a later bulletin that doesn't reprint it, and a Christmas Mass at the same
/// time as a weekly one is never dropped as a restatement. Both matter here —
/// without them the card would lose a parish's schedule the week its bulletin
/// moved on, and its 8:30 would vanish on Dec 25 (see
/// [displaceWeeklyOnChristmas]).

/// Which Mass of Christmas — the three a churchgoer chooses between.
enum ChristmasService {
  /// Dec 24, noon until 10 pm: the vigil Masses, where the families go.
  eve,

  /// Dec 24 from 10 pm through Dec 25 before 4 am: Midnight Mass and the
  /// late Masses. A `00:00` dated Dec 25 lands here, not on Christmas Day —
  /// it is the night of the 24th to everyone attending it.
  night,

  /// Dec 25 from 4 am.
  day,
}

extension ChristmasServiceLabel on ChristmasService {
  String get label => switch (this) {
        ChristmasService.eve => 'Christmas Eve',
        ChristmasService.night => 'Christmas night',
        ChristmasService.day => 'Christmas Day',
      };
}

/// A dated Mass of Christmas: Dec 24 from noon, or any time on Dec 25.
/// Dec 24 *morning* is an Advent weekday, not Christmas. Mirrors
/// `_is_christmas_mass` in bulletin-v2's `utils/sanitize.py`.
bool isChristmasMass(ScheduleEntry e) {
  final d = e.date;
  if (d == null || d.month != 12) return false;
  return d.day == 25 || (d.day == 24 && e.hour >= 12);
}

/// The [ChristmasService] a Mass belongs to, or null if it isn't one.
ChristmasService? christmasServiceOf(ScheduleEntry e) {
  if (!isChristmasMass(e)) return null;
  if (e.date!.day == 24) {
    return e.hour >= 22 ? ChristmasService.night : ChristmasService.eve;
  }
  return e.hour < 4 ? ChristmasService.night : ChristmasService.day;
}

/// The First Sunday of Advent: three Sundays before the last Sunday on or
/// before Dec 24 (which is the Fourth Sunday).
DateTime firstSundayOfAdvent(int year) {
  final eve = DateTime(year, 12, 24);
  // weekday: Mon=1 … Sun=7, so `% 7` is days back to the Sunday.
  return DateTime(year, 12, 24 - (eve.weekday % 7) - 21);
}

/// The clock the Christmas surfaces use to decide whether it is the season.
/// Production never reassigns it; a test sets it to a day in Advent, since
/// the card and the Home entry are otherwise only reachable four weeks a year.
@visibleForTesting
DateTime Function() christmasClock = _seasonClock;

/// `--dart-define=CHRISTMAS_NOW=2026-12-12` previews the season on a device
/// out of season. Debug builds only, like REAL_GPS: a release build always
/// reads the real date. It moves only the season decision — schedules and
/// countdowns keep the real clock.
const _christmasNow = String.fromEnvironment('CHRISTMAS_NOW');

DateTime _seasonClock() => kDebugMode && _christmasNow.isNotEmpty
    ? (DateTime.tryParse(_christmasNow) ?? DateTime.now())
    : DateTime.now();

/// The year whose Christmas the app is helping plan, or null out of season.
/// In season from the First Sunday of Advent through the end of Christmas Day
/// — the stretch in which parishes publish their schedules and people decide.
int? christmasSeasonYear(DateTime now) {
  final day = DateTime(now.year, now.month, now.day);
  final inSeason = !day.isBefore(firstSundayOfAdvent(now.year)) &&
      day.isBefore(DateTime(now.year, 12, 26));
  return inSeason ? now.year : null;
}

/// [christmasSeasonYear] for right now, on [christmasClock]. What the UI asks.
int? currentChristmasSeasonYear() => christmasSeasonYear(christmasClock());

/// Christmas Masses at least this many parishes must have posted before Home
/// offers to plan with them. Below it the planner mostly answers "not posted
/// yet", which is a poor first impression of a seasonal feature.
const int kChristmasPlannerMinParishes = 10;

/// [parish]'s Christmas Masses for [year] in the order they're celebrated,
/// cancelled ones left out.
List<ScheduleEntry> christmasMasses(Parish parish, int year) {
  DateTime at(ScheduleEntry e) =>
      DateTime(e.date!.year, e.date!.month, e.date!.day, e.hour, e.minute);
  return parish.massTimes
      .where((e) => isChristmasMass(e) && e.date!.year == year && !e.cancelled)
      .toList()
    ..sort((a, b) => at(a).compareTo(at(b)));
}

/// [masses] grouped by service, in service order, omitting empty groups.
Map<ChristmasService, List<ScheduleEntry>> groupByChristmasService(
    List<ScheduleEntry> masses) {
  final out = <ChristmasService, List<ScheduleEntry>>{};
  for (final s in ChristmasService.values) {
    final group = masses.where((e) => christmasServiceOf(e) == s).toList();
    if (group.isNotEmpty) out[s] = group;
  }
  return out;
}

/// How many distinct parishes have posted Christmas Masses for [year].
/// Counted by `parish_id`, not by record: a parish with two worship sites is
/// two records and one parish.
int parishesWithChristmasMasses(List<Parish> parishes, int year) => {
      for (final p in parishes)
        if (christmasMasses(p, year).isNotEmpty) p.parishId ?? p.name,
    }.length;

/// On Christmas Day a parish's printed Christmas Masses *are* its schedule:
/// the weekly Masses of that weekday don't also happen. Without this the
/// next-Mass banner, Home's tiles, the lists and the planner would all offer
/// Friday's 8:30 on Dec 25 2026 alongside — or instead of — the Christmas
/// Masses the bulletin actually lists.
///
/// Only when the parish has a dated Christmas *Day* Mass (4 am on): a lone
/// Midnight Mass says nothing about the morning, and a bulletin that prints
/// "Christmas Day: Sunday schedule" leaves no dated Mass to go by. Dec 24 is
/// never displaced — its morning Mass is an ordinary Advent weekday.
///
/// Mass entries only; confession and adoration have no dated replacements.
List<ScheduleEntry> displaceWeeklyOnChristmas(List<ScheduleEntry> masses) {
  final days = {
    for (final e in masses)
      if (!e.cancelled && christmasServiceOf(e) == ChristmasService.day)
        DateTime(e.date!.year, 12, 25),
  };
  if (days.isEmpty) return masses;
  List<DateTime> on(ScheduleEntry e) =>
      days.where((d) => d.weekday == e.dayOfWeek).toList();
  return [
    for (final e in masses)
      if (e.isDated || on(e).isEmpty) e else e.displacedOnDays(on(e)),
  ];
}

/// One planner answer: a parish and its Masses in the chosen service.
class ChristmasHit {
  final Parish parish;
  final List<ScheduleEntry> masses;
  final double? miles;

  const ChristmasHit(this.parish, this.masses, this.miles);
}

/// The Christmas planner's answer: parishes within [radiusMiles] of [origin]
/// with a [service] Mass, nearest first — plus how many parishes in reach
/// haven't posted Christmas times at all, so an empty or thin list says why.
({List<ChristmasHit> hits, int notPosted}) christmasHits({
  required List<Parish> parishes,
  required ChristmasService service,
  required int year,
  required LatLng origin,
  required double radiusMiles,
}) {
  final hits = <ChristmasHit>[];
  final silent = <String>{};
  for (final p in parishes) {
    if (p.latitude == null || p.longitude == null) continue;
    final miles =
        PlanPlace.milesBetween(origin, LatLng(p.latitude!, p.longitude!));
    if (miles > radiusMiles) continue;
    final all = christmasMasses(p, year);
    if (all.isEmpty) {
      silent.add(p.parishId ?? p.name);
      continue;
    }
    final these = all.where((e) => christmasServiceOf(e) == service).toList();
    if (these.isNotEmpty) hits.add(ChristmasHit(p, these, miles));
  }
  hits.sort((a, b) => a.miles!.compareTo(b.miles!));
  return (hits: hits, notPosted: silent.length);
}

/// A Mass note worth showing under a Christmas heading. Bulletins label
/// these Masses with the occasion — "Christmas Eve Mass", "Midnight Mass",
/// "Christmas Day (Mass during the Day)" — which the card's own headings
/// already say; only something beyond that ("Children's Mass", "Carols at
/// 11:30") earns a line.
String? christmasNote(ScheduleEntry e) {
  final note = e.displayNote?.trim();
  if (note == null || note.isEmpty) return null;
  final words = note
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z\s]"), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  return words.every(_occasionWords.contains) ? null : note;
}

const _occasionWords = {
  'christmas', 'eve', 'day', 'night', 'midnight', 'vigil', 'dawn', 'mass',
  'masses', 'of', 'the', 'at', 'during', 'in', 'on', 'and', 'nativity',
  'lord', 'solemnity', 'holy', 'a',
};
