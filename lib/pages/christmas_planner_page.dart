import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../main.dart'
    show
        kBackgroundColor,
        kBackgroundColorDark,
        kCardBorderDark,
        kCardColor,
        kCardColorDark,
        cardBorderFor,
        goldTextAccentFor,
        themeNotifier;
import '../models/parish.dart';
import '../theme/app_text.dart';
import '../utils/christmas.dart';
import '../utils/layout_scale.dart';
import '../utils/plan_place.dart';
import '../utils/plan_query.dart' show kNearMeRadiusMiles;
import '../utils/schedule_parser.dart';
import '../widgets/christmas_schedule_card.dart' show christmasTimeLabel;
import '../widgets/language_badge.dart';
import '../widgets/place_picker_sheet.dart';
import 'parish_detail_page.dart';

/// Christmas Masses near you — the Home "Christmas" button's page.
///
/// Pick a Mass (Christmas Eve, Midnight Mass, Christmas Morning) and a place;
/// every parish in reach that has posted one is listed with all of its times
/// for it, nearest first. At Christmas people choose a time that suits the
/// family and then a church, so each parish's whole answer is shown rather
/// than its earliest fit, as the everyday planner does.
class ChristmasPlannerPage extends StatefulWidget {
  final List<Parish> parishes;

  /// Null when the device has no fix; the page then asks for a city or ZIP.
  final LatLng? userLocation;

  final int year;

  const ChristmasPlannerPage({
    super.key,
    required this.parishes,
    required this.userLocation,
    required this.year,
  });

  @override
  State<ChristmasPlannerPage> createState() => _ChristmasPlannerPageState();
}

class _ChristmasPlannerPageState extends State<ChristmasPlannerPage> {
  late ChristmasService _service = _defaultService(christmasNow());

  /// Null means near the user.
  PlanPlace? _place;

  /// Widened by "Show parishes farther away"; null is the place's own reach.
  double? _radius;

  bool get _isDark => themeNotifier.isDarkMode;

  /// On the night itself, open on what's still ahead.
  ChristmasService _defaultService(DateTime now) {
    if (now.year == widget.year && now.month == 12) {
      if (now.day == 25) return ChristmasService.morning;
      if (now.day == 24 && now.hour >= 21) return ChristmasService.midnight;
    }
    return ChristmasService.eve;
  }

  /// On Christmas Day only the morning is left to choose, so the page shows
  /// that one button and drops the choice. Masses already past stay listed
  /// (the planner never hides them).
  bool get _isChristmasDay {
    final now = christmasNow();
    return now.year == widget.year && now.month == 12 && now.day == 25;
  }

  LatLng? get _origin => _place?.center ?? widget.userLocation;
  double get _baseRadius => _place?.radiusMiles ?? kNearMeRadiusMiles;
  double get _currentRadius => _radius ?? _baseRadius;

  ({List<ChristmasHit> hits, int notPosted}) _hits(
          ChristmasService service, double radius) =>
      christmasHits(
        parishes: widget.parishes,
        service: service,
        year: widget.year,
        origin: _origin!,
        radiusMiles: radius,
      );

  Future<void> _choosePlace() async {
    final pick = await showPlacePicker(
      context,
      parishes: widget.parishes,
      hasLocation: widget.userLocation != null,
      accent: goldTextAccentFor(isDark: _isDark),
    );
    if (pick == null || !mounted) return;
    setState(() {
      _place = pick.place;
      _radius = null;
    });
  }

  void _openParish(Parish p) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParishDetailPage(parish: p, focusChristmas: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final accent = goldTextAccentFor(isDark: isDark);
    final backgroundColor = isDark ? kBackgroundColorDark : kBackgroundColor;
    final cardColor = isDark ? kCardColorDark : kCardColor;
    final textColor = isDark ? Colors.white : Colors.black87;
    final subtextColor = isDark ? Colors.white70 : Colors.black54;

    final origin = _origin;
    final radius = _currentRadius;
    final answer = origin == null ? null : _hits(_service, radius);
    // The nearest posted parish past the current reach, if any: what
    // "Show parishes farther away" widens to.
    final farther = origin == null
        ? null
        : _hits(_service, double.infinity)
            .hits
            .where((h) => h.miles! > radius)
            .firstOrNull;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: accent),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Christmas Masses',
          style:
              GoogleFonts.inter(color: textColor, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (!_isChristmasDay) ...[
            _label('Which Mass', accent),
            const SizedBox(height: 10),
          ],
          _serviceButtons(accent, cardColor, textColor, isDark),
          const SizedBox(height: 24),
          _label('Near', accent),
          const SizedBox(height: 10),
          _placeRow(radius, accent, cardColor, textColor, subtextColor, isDark),
          const SizedBox(height: 24),
          if (answer == null)
            _message(
              'Choose a city or ZIP to see the Christmas Masses near it.',
              subtextColor,
            )
          else ...[
            if (answer.hits.isEmpty)
              _message(
                'No ${_plural(_service)} posted within '
                '${_miles(radius)} yet.',
                subtextColor,
              )
            else ...[
              Text(
                '${_count(answer.hits.length)} · nearest first',
                style: AppText.caption(color: subtextColor),
              ),
              const SizedBox(height: 10),
              for (final hit in answer.hits) ...[
                _HitCard(
                  hit: hit,
                  accent: accent,
                  cardColor: cardColor,
                  textColor: textColor,
                  subtextColor: subtextColor,
                  isDark: isDark,
                  onTap: () => _openParish(hit.parish),
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (answer.notPosted > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${_count(answer.notPosted)} within ${_miles(radius)} '
                  "${answer.notPosted == 1 ? "hasn't" : "haven't"} posted "
                  'Christmas times yet. More appear each week as bulletins '
                  'announce them.',
                  style: AppText.body(color: subtextColor),
                ),
              ),
            if (farther != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _radius =
                      math.max(radius + 10, farther.miles!.ceilToDouble())),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.zoom_out_map, size: 18),
                  label: Text(
                    'Show parishes farther away',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  static String _count(int n) => n == 1 ? '1 parish' : '$n parishes';

  static String _miles(double m) => '${m.round()} mi';

  static String _plural(ChristmasService s) => switch (s) {
        ChristmasService.eve => 'Christmas Eve Masses',
        ChristmasService.midnight => 'Midnight Masses',
        ChristmasService.morning => 'Christmas Morning Masses',
      };

  Widget _label(String text, Color accent) => Text(
        text.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: accent,
        ),
      );

  Widget _message(String text, Color subtextColor) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: AppText.body(color: subtextColor)),
      );

  static IconData _icon(ChristmasService s) => switch (s) {
        ChristmasService.eve => Icons.wb_twilight,
        ChristmasService.midnight => Icons.nightlight_round,
        ChristmasService.morning => Icons.wb_sunny_rounded,
      };

  /// Three buttons across; stacked full-width at large text, where a third
  /// of the screen can't hold "Christmas". Christmas Morning alone on the day.
  Widget _serviceButtons(
      Color accent, Color cardColor, Color textColor, bool isDark) {
    final stacked = context.prefersStackedLayout;
    final services =
        _isChristmasDay ? [ChristmasService.morning] : ChristmasService.values;
    final buttons = [
      for (final s in services)
        _ServiceButton(
          icon: _icon(s),
          label: s.label,
          selected: s == _service,
          horizontal: stacked,
          accent: accent,
          cardColor: cardColor,
          textColor: textColor,
          isDark: isDark,
          onTap: () => setState(() => _service = s),
        ),
    ];
    if (stacked) {
      return Column(
        children: [
          for (final (i, b) in buttons.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            b,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in buttons.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: b),
          ],
        ],
      ),
    );
  }

  Widget _placeRow(double radius, Color accent, Color cardColor,
      Color textColor, Color subtextColor, bool isDark) {
    final place = _place;
    final String title;
    if (place != null) {
      title = RegExp(r'^\d').hasMatch(place.label)
          ? 'ZIP ${place.label}'
          : place.label;
    } else {
      title = widget.userLocation != null ? 'Near you' : 'Choose a city or ZIP';
    }
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _choosePlace,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? kCardBorderDark
                  : Colors.black.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: [
              Icon(
                place == null && widget.userLocation != null
                    ? Icons.my_location
                    : Icons.location_on,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.bodyLarge(color: textColor)),
                    if (_origin != null)
                      Text('Within ${_miles(radius)}',
                          style: AppText.caption(color: subtextColor)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Change',
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600, color: accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the three Masses of Christmas, as a big toggle.
class _ServiceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool horizontal;
  final Color accent;
  final Color cardColor;
  final Color textColor;
  final bool isDark;
  final VoidCallback onTap;

  const _ServiceButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.horizontal,
    required this.accent,
    required this.cardColor,
    required this.textColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final align =
        horizontal ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = horizontal ? TextAlign.start : TextAlign.center;
    final texts = [
      Text(
        label,
        textAlign: textAlign,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.2,
          color: textColor,
        ),
      ),
    ];
    final iconWidget = Icon(icon, color: accent, size: 26);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.14) : cardColor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? accent
                    : (isDark
                        ? kCardBorderDark
                        : Colors.black.withValues(alpha: 0.08)),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: horizontal
                ? Row(
                    children: [
                      const SizedBox(width: 6),
                      iconWidget,
                      const SizedBox(width: 14),
                      Expanded(
                        child:
                            Column(crossAxisAlignment: align, children: texts),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: align,
                    children: [iconWidget, const SizedBox(height: 8), ...texts],
                  ),
          ),
        ),
      ),
    );
  }
}

/// A parish and its times for the chosen Mass; tap for the parish, opened on
/// its Christmas Schedule.
class _HitCard extends StatelessWidget {
  final ChristmasHit hit;
  final Color accent;
  final Color cardColor;
  final Color textColor;
  final Color subtextColor;
  final bool isDark;
  final VoidCallback onTap;

  const _HitCard({
    required this.hit,
    required this.accent,
    required this.cardColor,
    required this.textColor,
    required this.subtextColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final miles = hit.miles!;
    final distance = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '${miles < 10 ? miles.toStringAsFixed(1) : miles.round()} mi',
        style: AppText.label(color: accent),
      ),
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          hit.parish.name,
          style: GoogleFonts.cormorantGaramond(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: textColor,
          ),
        ),
        if (hit.parish.city.isNotEmpty)
          Text(hit.parish.city, style: AppText.caption(color: subtextColor)),
      ],
    );
    final notes = [
      for (final e in hit.masses)
        if (christmasNote(e) case final String note)
          '${christmasTimeLabel(e)} · $note',
    ];

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: cardBorderFor(isDark: isDark),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // At large text the distance can't share the name's row.
                if (context.prefersStackedLayout) ...[
                  name,
                  const SizedBox(height: 6),
                  distance,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 8),
                      distance,
                    ],
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final e in hit.masses) _timePill(e)],
                ),
                for (final note in notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child:
                        Text(note, style: AppText.caption(color: subtextColor)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _timePill(ScheduleEntry e) {
    final badge = e.languageBadge;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: accent.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              christmasTimeLabel(e),
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 6),
            LanguageBadge(label: badge, color: accent, tooltip: e.language),
          ],
        ],
      ),
    );
  }
}
