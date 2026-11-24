import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../main.dart' show kTextDark, themeNotifier, goldTextAccentFor;
import '../models/parish.dart';
import '../theme/app_text.dart';
import '../utils/christmas.dart';
import '../utils/plan_place.dart';
import '../utils/plan_query.dart' show kNearMeRadiusMiles;
import 'christmas_schedule_card.dart' show christmasTimeLabel;
import 'language_badge.dart';
import 'plan_words.dart';

/// "Show me Christmas Eve near Lakewood" — the planner sentence, for
/// Christmas. Opened in a sheet from Home's "Make your Christmas plans".
///
/// Every parish in reach that has posted a Mass for the chosen service, with
/// all of its times for it, nearest first: at Christmas people pick a time
/// that suits the family and then a church, so the whole of each parish's
/// answer is shown rather than its earliest fit, as the everyday planner does.
class ChristmasPlanCard extends StatefulWidget {
  final List<Parish> parishes;

  /// Null when the device has no fix; the place word then starts empty and
  /// asks for a city or ZIP.
  final LatLng? userLocation;

  final int year;
  final void Function(Parish parish) onOpenParish;

  const ChristmasPlanCard({
    super.key,
    required this.parishes,
    required this.userLocation,
    required this.year,
    required this.onOpenParish,
  });

  @override
  State<ChristmasPlanCard> createState() => _ChristmasPlanCardState();
}

class _ChristmasPlanCardState extends State<ChristmasPlanCard> {
  ChristmasService _service = ChristmasService.eve;

  /// Null means near the user.
  PlanPlace? _place;

  bool get _isDark => themeNotifier.isDarkMode;

  /// What each choice covers — the boundaries are ours, so say them.
  static String _hint(ChristmasService s) => switch (s) {
        ChristmasService.eve => 'Vigil Masses, Dec 24 from noon until 10 pm',
        ChristmasService.night =>
          'Midnight Mass and late Masses, 10 pm until 4 am',
        ChristmasService.day => 'Dec 25 from 4 am',
      };

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final accent = goldTextAccentFor(isDark: isDark);
    final textColor = isDark ? kTextDark : Colors.black87;
    final subtextColor = isDark ? Colors.white70 : Colors.black54;
    final sentence = AppText.bodyLarge(color: textColor);

    final origin = _place?.center ?? widget.userLocation;
    final answer = origin == null
        ? null
        : christmasHits(
            parishes: widget.parishes,
            service: _service,
            year: widget.year,
            origin: origin,
            radiusMiles: _place?.radiusMiles ?? kNearMeRadiusMiles,
          );

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star_rounded, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Christmas Masses',
                    style: AppText.titleLarge(color: textColor)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Text('Show me', style: sentence),
              MenuWord<ChristmasService>(
                label: _service.label,
                values: ChristmasService.values,
                itemLabel: (s) => s.label,
                onSelected: (s) => setState(() => _service = s),
                accent: accent,
              ),
              Text('near', style: sentence),
              PlaceWord(
                parishes: widget.parishes,
                place: _place,
                hasLocation: widget.userLocation != null,
                onChanged: (p) => setState(() => _place = p),
                accent: accent,
                hintColor: subtextColor,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(_hint(_service), style: AppText.caption(color: subtextColor)),
          const SizedBox(height: 14),
          Divider(height: 1, color: subtextColor.withValues(alpha: 0.2)),
          const SizedBox(height: 6),
          if (answer == null)
            _note("Type a city or ZIP code to see what's there.", subtextColor)
          else ...[
            if (answer.hits.isEmpty)
              _note(
                  'No ${_service.label} Masses posted near here yet. '
                  'Try another time or place.',
                  subtextColor)
            else
              for (final hit in answer.hits)
                _hitRow(hit, accent, textColor, subtextColor),
            if (answer.notPosted > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  answer.notPosted == 1
                      ? '1 parish nearby hasn\'t posted its Christmas times '
                          'yet. More appear as bulletins announce them.'
                      : '${answer.notPosted} parishes nearby haven\'t posted '
                          'their Christmas times yet. More appear as '
                          'bulletins announce them.',
                  style: AppText.caption(color: subtextColor),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _note(String text, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(text, style: AppText.body(color: color)),
      );

  Widget _hitRow(
      ChristmasHit hit, Color accent, Color textColor, Color subtextColor) {
    final timeStyle = GoogleFonts.inter(
        fontSize: 14, fontWeight: FontWeight.w700, height: 1.4, color: accent);
    return InkWell(
      onTap: () => widget.onOpenParish(hit.parish),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.parish.name,
                    // Fresh, so the weight picks the semibold file (see
                    // wordStyle in plan_words.dart).
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                        color: textColor),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final e in hit.masses)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(christmasTimeLabel(e), style: timeStyle),
                            if (e.languageBadge != null) ...[
                              const SizedBox(width: 4),
                              LanguageBadge(
                                  label: e.languageBadge!,
                                  color: accent,
                                  tooltip: e.language),
                            ],
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (hit.miles != null) ...[
              const SizedBox(width: 8),
              Text(
                '${hit.miles!.toStringAsFixed(1)} mi',
                style: AppText.caption(color: subtextColor),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
