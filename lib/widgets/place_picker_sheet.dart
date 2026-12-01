import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../main.dart' show kCardColor, kCardColorDark, themeNotifier;
import '../models/parish.dart';
import '../theme/app_text.dart';
import '../utils/plan_place.dart';

/// What the picker returned: a place, or "near me" when [place] is null.
/// Wrapped so that dismissing the sheet (a plain null) can't be mistaken for
/// choosing "near me".
class PlacePick {
  final PlanPlace? place;
  const PlacePick(this.place);
}

/// A full-height search for where to look: "Near me", or any city or ZIP we
/// have a parish in. Answers from our own parish data, like the planner's
/// place word ([PlanPlace]) — nothing is geocoded and nothing leaves the
/// phone. Resolves to null if dismissed.
///
/// A list to tap rather than a word to type into: on a full-screen page there
/// is room to show every city, which beats guessing at spellings, and "Near
/// me" sits at the top where it can be found again.
Future<PlacePick?> showPlacePicker(
  BuildContext context, {
  required List<Parish> parishes,
  required bool hasLocation,
  required Color accent,
}) {
  final isDark = themeNotifier.isDarkMode;
  return showModalBottomSheet<PlacePick>(
    context: context,
    backgroundColor: isDark ? kCardColorDark : kCardColor,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: PlacePickerSheet(
        parishes: parishes,
        hasLocation: hasLocation,
        accent: accent,
      ),
    ),
  );
}

class PlacePickerSheet extends StatefulWidget {
  final List<Parish> parishes;
  final bool hasLocation;
  final Color accent;

  const PlacePickerSheet({
    super.key,
    required this.parishes,
    required this.hasLocation,
    required this.accent,
  });

  @override
  State<PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends State<PlacePickerSheet> {
  final _controller = TextEditingController();
  late final Map<String, int> _cityCounts = {
    for (final city in PlanPlace.cities(widget.parishes))
      city: widget.parishes.where((p) => p.city == city).length,
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _pick(PlanPlace? place) =>
      Navigator.pop(context, PlacePick(place));

  /// Cities matching [q]: those starting with it first, then any containing
  /// it — so "par" lists Parkman and the Parmas before Brook Park, and
  /// "heights" still finds every Heights.
  List<String> _matches(String q) {
    final cities = _cityCounts.keys.toList();
    if (q.isEmpty) return cities;
    final lower = q.toLowerCase();
    return [
      ...cities.where((c) => c.toLowerCase().startsWith(lower)),
      ...cities.where((c) =>
          !c.toLowerCase().startsWith(lower) && c.toLowerCase().contains(lower)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeNotifier.isDarkMode;
    final textColor = isDark ? Colors.white : Colors.black87;
    final subtextColor = isDark ? Colors.white70 : Colors.black54;
    final q = _controller.text.trim();
    final zip = RegExp(r'^\d').hasMatch(q)
        ? PlanPlace.resolve(q, widget.parishes)
        : null;
    final cities = zip == null ? _matches(q) : const <String>[];

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('Search near',
                      style: AppText.titleLarge(color: textColor)),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: Icon(Icons.close, color: subtextColor),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: TextField(
              controller: _controller,
              onChanged: (_) => setState(() {}),
              onSubmitted: (text) {
                final place = PlanPlace.resolve(text, widget.parishes);
                if (place != null) _pick(place);
              },
              textInputAction: TextInputAction.search,
              style: GoogleFonts.inter(fontSize: 16, color: textColor),
              cursorColor: widget.accent,
              decoration: InputDecoration(
                hintText: 'City or ZIP code',
                hintStyle: GoogleFonts.inter(fontSize: 16, color: subtextColor),
                prefixIcon: Icon(Icons.search, color: subtextColor),
                filled: true,
                fillColor: (isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: widget.accent, width: 1.5),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 20),
              children: [
                if (widget.hasLocation && q.isEmpty)
                  _option(
                    icon: Icons.my_location,
                    title: 'Near me',
                    subtitle: "This phone's location",
                    onTap: () => _pick(null),
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                if (zip != null)
                  _option(
                    icon: Icons.pin_drop_outlined,
                    title: 'ZIP ${zip.label}',
                    onTap: () => _pick(zip),
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                for (final city in cities)
                  _option(
                    icon: Icons.location_city,
                    title: city,
                    subtitle: _cityCounts[city] == 1
                        ? '1 parish'
                        : '${_cityCounts[city]} parishes',
                    onTap: () =>
                        _pick(PlanPlace.resolve(city, widget.parishes)),
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                if (q.isNotEmpty && zip == null && cities.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      RegExp(r'^\d').hasMatch(q)
                          ? 'No parishes near ZIP $q. Try a ZIP in the Diocese '
                              'of Cleveland, or a city.'
                          : 'No parishes in "$q". Try a city or ZIP in the '
                              'Diocese of Cleveland.',
                      style: AppText.body(color: subtextColor),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _option({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    required Color textColor,
    required Color subtextColor,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: widget.accent, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyLarge(color: textColor)),
                  if (subtitle != null)
                    Text(subtitle, style: AppText.caption(color: subtextColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
