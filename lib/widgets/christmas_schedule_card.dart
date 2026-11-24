import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../main.dart' show cardBorderFor;
import '../theme/app_text.dart';
import '../utils/christmas.dart';
import '../utils/layout_scale.dart';
import '../utils/schedule_parser.dart';
import 'language_badge.dart';
import 'plan_words.dart' show weekdayName;

/// A parish's Christmas Masses, grouped Eve / night / Day — shown on the
/// parish page through Advent, above the standing schedule rather than inside
/// it. Before the parish has posted, it says so: "not posted yet" is the
/// honest answer for most parishes in early December, and an absent card
/// would read as "no Christmas Masses".
class ChristmasScheduleCard extends StatelessWidget {
  /// This year's Christmas Masses, as [christmasMasses] returns them.
  final List<ScheduleEntry> masses;
  final int year;
  final Color accent;
  final Color cardColor;
  final Color textColor;
  final Color subtextColor;
  final bool isDark;

  /// Opens the parish bulletin; null when there is none to open.
  final VoidCallback? onOpenBulletin;

  const ChristmasScheduleCard({
    super.key,
    required this.masses,
    required this.year,
    required this.accent,
    required this.cardColor,
    required this.textColor,
    required this.subtextColor,
    required this.isDark,
    this.onOpenBulletin,
  });

  @override
  Widget build(BuildContext context) {
    final groups = groupByChristmasService(masses);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: cardBorderFor(isDark: isDark),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          const SizedBox(height: 16),
          if (groups.isEmpty)
            _notPosted()
          else
            for (final (i, entry) in groups.entries.indexed)
              _section(context, entry.key, entry.value, isFirst: i == 0),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.star_rounded, color: accent, size: 26),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            'Christmas Masses',
            style: GoogleFonts.cormorantGaramond(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _notPosted() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Not posted yet. Parishes announce their Christmas Masses in the '
          'bulletin during Advent, and they\'ll appear here as soon as this '
          'one does.',
          style: AppText.body(color: subtextColor),
        ),
        if (onOpenBulletin != null) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: onOpenBulletin,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            child: Text(
              'Check the latest bulletin →',
              style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600, color: accent),
            ),
          ),
        ],
      ],
    );
  }

  /// "Thu, Dec 24" for the services that sit on one day. Christmas night
  /// straddles two, and its name already says when.
  String? _dateLabel(ChristmasService s) => switch (s) {
        ChristmasService.eve => _day(DateTime(year, 12, 24)),
        ChristmasService.day => _day(DateTime(year, 12, 25)),
        ChristmasService.night => null,
      };

  static String _day(DateTime d) =>
      '${weekdayName(d.weekday).substring(0, 3)}, Dec ${d.day}';

  Widget _section(
      BuildContext context, ChristmasService s, List<ScheduleEntry> rows,
      {required bool isFirst}) {
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(s),
          const SizedBox(height: 8),
          for (final e in rows) _row(context, e),
        ],
      ),
    );
  }

  /// "CHRISTMAS EVE · THU, DEC 24" and a rule to the edge, as the Mass card's
  /// section labels have — when it fits on one line. Measured rather than
  /// flexed: a Flexible label and an Expanded rule split the row in half, so
  /// the label wrapped at 1× with the rule floating beside its first line.
  /// When it can't fit, the label wraps alone and the rule is dropped.
  Widget _sectionLabel(ChristmasService s) {
    final date = _dateLabel(s);
    final label = (date == null ? s.label : '${s.label} · $date').toUpperCase();
    final style = GoogleFonts.inter(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      color: accent,
    );
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      // Room for the gap and a rule long enough to read as one.
      if (painter.width + 8 + 24 > constraints.maxWidth) {
        return Text(label, style: style);
      }
      return Row(
        children: [
          Text(label, style: style),
          const SizedBox(width: 8),
          Expanded(
            child: Container(height: 1, color: accent.withValues(alpha: 0.18)),
          ),
        ],
      );
    });
  }

  Widget _row(BuildContext context, ScheduleEntry e) {
    final note = christmasNote(e);
    final badge = e.languageBadge;
    final time = Text(
      christmasTimeLabel(e),
      style: GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
    );
    final noteText = note == null
        ? null
        : Text(note, style: AppText.body(color: subtextColor));
    final timeAndBadge = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: time),
        if (badge != null) ...[
          const SizedBox(width: 6),
          LanguageBadge(label: badge, color: accent, tooltip: e.language),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      // At large text the note can't share the row with the time; it goes
      // underneath, where it keeps the full width.
      child: context.prefersStackedLayout || noteText == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                timeAndBadge,
                if (noteText != null) noteText,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: context.scaled(116), child: timeAndBadge),
                const SizedBox(width: 8),
                Expanded(
                    child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: noteText,
                )),
              ],
            ),
    );
  }
}

/// "Midnight" for a 00:00 Mass, which is what the parish calls it and what
/// "12:00 AM" leaves people second-guessing; otherwise the usual time.
String christmasTimeLabel(ScheduleEntry e) =>
    e.hour == 0 && e.minute == 0 ? 'Midnight' : e.timeLabel;
