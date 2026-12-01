import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../main.dart' show cardBorderFor;
import '../theme/app_text.dart';
import '../utils/christmas.dart';
import '../utils/layout_scale.dart';
import '../utils/schedule_parser.dart';
import 'custom_icons.dart';
import 'language_badge.dart';
import 'plan_words.dart' show weekdayName;

/// A parish's "Christmas Schedule": its Christmas Masses, grouped Eve /
/// Midnight / Morning, and its extra Advent confessions — shown on the parish
/// page through Advent, below the standing schedule rather than inside it
/// (a link under the next-Mass banner points down to it). Before the parish
/// has posted, it says so: "not posted yet" is the honest answer for most
/// parishes in early December, and an absent card would read as "no
/// Christmas Masses".
class ChristmasScheduleCard extends StatelessWidget {
  /// This year's Christmas Masses, as [christmasMasses] returns them.
  final List<ScheduleEntry> masses;

  /// Advent's extra confession times, as [adventConfessions] returns them.
  final List<ScheduleEntry> confessions;
  final int year;
  final Color accent;

  /// The confession section's label: violet, Advent's colour and the app's
  /// confession hue alike.
  final Color confessionAccent;
  final Color cardColor;
  final Color textColor;
  final Color subtextColor;
  final bool isDark;

  /// Opens the parish bulletin; null when there is none to open.
  final VoidCallback? onOpenBulletin;

  const ChristmasScheduleCard({
    super.key,
    required this.masses,
    this.confessions = const [],
    required this.year,
    required this.accent,
    required this.confessionAccent,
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
          const SizedBox(height: 20),
          _sectionLabel('Advent confessions', confessionAccent),
          const SizedBox(height: 8),
          if (confessions.isEmpty)
            Text(
              'No extra Advent times listed. The regular times are under '
              'Confession Times.',
              style: AppText.body(color: subtextColor),
            )
          else
            for (final e in confessions) _confessionRow(e),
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
          child: CustomIcon.christmasTree(color: accent, size: 26),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            'Christmas Schedule',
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
          'Christmas Masses aren\'t posted yet. Parishes announce them in '
          'the bulletin during Advent, and they\'ll appear here as soon as '
          'this one does.',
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

  /// "Thu, Dec 24" for the services that sit on one day. Midnight Mass
  /// straddles two, and its name already says when.
  String? _dateLabel(ChristmasService s) => switch (s) {
        ChristmasService.eve => _day(DateTime(year, 12, 24)),
        ChristmasService.morning => _day(DateTime(year, 12, 25)),
        ChristmasService.midnight => null,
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
          _sectionLabel(_serviceLabel(s), accent),
          const SizedBox(height: 8),
          for (final e in rows) _row(context, e),
        ],
      ),
    );
  }

  String _serviceLabel(ChristmasService s) {
    final date = _dateLabel(s);
    return date == null ? s.label : '${s.label} · $date';
  }

  /// "CHRISTMAS EVE · THU, DEC 24" and a rule to the edge, as the Mass card's
  /// section labels have — when it fits on one line. Measured rather than
  /// flexed: a Flexible label and an Expanded rule split the row in half, so
  /// the label wrapped at 1× with the rule floating beside its first line.
  /// When it can't fit, the label wraps alone and the rule is dropped.
  Widget _sectionLabel(String text, Color ink) {
    final label = text.toUpperCase();
    final style = GoogleFonts.inter(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      color: ink,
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
            child: Container(height: 1, color: ink.withValues(alpha: 0.18)),
          ),
        ],
      );
    });
  }

  /// "Wed, Dec 16 · 7:00 – 9:00 PM", the note on its own line beneath. Always
  /// stacked: confession notes run long ("Communal Penance Service at St. John
  /// Nepomucene") and a side-by-side tail would starve the time.
  Widget _confessionRow(ScheduleEntry e) {
    final note = e.displayNote;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${adventConfessionDayLabel(e)} · ${e.timeLabel}',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          if (note != null) Text(note, style: AppText.body(color: subtextColor)),
        ],
      ),
    );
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

/// The pointer to the Christmas Schedule from the top of the parish page,
/// under the next-Mass banner: the card itself sits below the standing
/// schedule, where nobody would find it by scrolling in December. Says what
/// is there before you go — "4 Masses posted" or "not posted yet".
class ChristmasScheduleLink extends StatelessWidget {
  final List<ScheduleEntry> masses;
  final List<ScheduleEntry> confessions;
  final Color accent;
  final Color textColor;
  final Color subtextColor;
  final VoidCallback onTap;

  const ChristmasScheduleLink({
    super.key,
    required this.masses,
    required this.confessions,
    required this.accent,
    required this.textColor,
    required this.subtextColor,
    required this.onTap,
  });

  String get _status {
    if (masses.isNotEmpty) {
      return masses.length == 1 ? '1 Mass posted' : '${masses.length} Masses posted';
    }
    if (confessions.isNotEmpty) return 'Advent confessions posted';
    return 'Not posted yet';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CustomIcon.christmasTree(color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Christmas Schedule',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    Text(_status, style: AppText.caption(color: subtextColor)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_downward_rounded, color: accent, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Midnight" for a 00:00 Mass, which is what the parish calls it and what
/// "12:00 AM" leaves people second-guessing; otherwise the usual time.
String christmasTimeLabel(ScheduleEntry e) =>
    e.hour == 0 && e.minute == 0 ? 'Midnight' : e.timeLabel;
