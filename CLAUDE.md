# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

ParishFinder is a Flutter mobile application for finding Catholic parishes and mass times in the Cleveland/Akron, Ohio area. It provides two main features:
1. **Research a Parish** - Search parishes by name, city, or ZIP code
2. **Find a Parish Near Me** - Interactive map showing nearby parishes using GPS

## Commands

```bash
flutter pub get              # Install dependencies
flutter analyze              # Run static analysis (uses flutter_lints)
flutter test                 # Run all tests
flutter test test/schedule_parser_test.dart  # Run a single test file

flutter run                  # Run on default device (Linux desktop in dev)
flutter run -d linux         # Run on Linux desktop
flutter run -d chrome        # Run in Chrome (requires Chrome installed)

flutter build apk            # Build Android APK
flutter build ios            # Build iOS (requires macOS)
flutter build linux          # Build Linux desktop
```

## Architecture

### Application Flow

```
main.dart (ParishFinderApp)
    └── RootShell (bottom NavigationBar over an IndexedStack — tabs keep state)
            ├── Home tab     → HomePage
            │                    ├── inline search → ParishDetailPage
            │                    ├── "Looking for" quick filters → FilteredParishListPage → ParishDetailPage
            │                    ├── "Plan ahead" (on the Looking-for heading) → planner sheet
            │                    │     (PlanVisitCard) → ParishDetailPage, or "See all" → FilteredParishListPage
            │                    ├── "Christmas" (a fourth Looking-for button, Advent only)
            │                    │     → ChristmasPlannerPage → ParishDetailPage (opened on
            │                    │     its Christmas Schedule)
            │                    ├── nearby / next-mass tiles → ParishDetailPage
            │                    └── liturgical day tile
            ├── Map tab      → FindParishNearMePage (inTab) → ParishDetailPage
            └── My Parishes  → FavoritesPage (inTab) → ParishDetailPage
```

`ResearchParishPage` still exists as a standalone search page but is no longer the
primary entry point — HomePage has inline search.

### Core Files

| File | Purpose |
|------|---------|
| `lib/main.dart` | Entry point, theme constants, `ThemeNotifier`, `FavoritesManager`, `RootShell` (bottom nav), `HomePage`, and the Settings/Feedback/About/Favorites pages |
| `lib/models/parish.dart` | `Parish` model with `fromJson`; schedules parsed into `ScheduleEntry` lists |
| `lib/services/parish_service.dart` | Remote JSON loader with local cache; global `parishService` singleton |
| `lib/utils/schedule_parser.dart` | Structured `ScheduleEntry` + occurrence math (schedule parser) |
| `lib/services/liturgical_service.dart` | Offline Computus baseline + best-effort calapi enrichment |
| `lib/services/feedback_client.dart` | POSTs feedback to the Cloudflare Worker endpoint |
| `lib/widgets/` | Stained-glass header, mass/timeline schedule cards, next-mass banner/tile, liturgical day tile, custom icons |
| `lib/utils/plan_place.dart` | `PlanPlace`: a city or ZIP resolved from our own parish data (no geocoding), with a reach radius |
| `lib/utils/plan_query.dart` | `planHits`: the planner's answer — one hit per parish on a given day/period/place |
| `lib/widgets/plan_words.dart` | `MenuWord` / `PlaceWord`: the tappable-word controls shared by the planner sheet and the list filter panel |
| `lib/widgets/plan_visit_card.dart` | The "Show me … near …" planner sentence and its results (shown in a sheet from Home) |
| `lib/utils/map_clustering.dart` | `clusterByScreenDistance`: merges map pins closer than a radius into count bubbles |
| `lib/utils/christmas.dart` | Christmas: which dated Masses are Christmas (Dec 24 from noon, Dec 25), Eve / Midnight / Morning grouping, Advent confessions, the Advent season window, the planner query, and the Dec 25 displacement rule |
| `lib/widgets/christmas_schedule_card.dart` | The parish page's "Christmas Schedule" card (Masses + Advent confessions; Advent only, near the bottom) and `ChristmasScheduleLink`, the pointer to it under the next-Mass banner |
| `lib/widgets/place_picker_sheet.dart` | `showPlacePicker`: a full-height "Near me" / city / ZIP search, from our own parish data (used by the Christmas planner) |

### Pages

| Page | Purpose |
|------|---------|
| `lib/pages/parish_detail_page.dart` | Full parish detail: header, schedules, contact, bulletin, feedback |
| `lib/pages/filtered_parish_list_page.dart` | Mass/Confession/Adoration lists. Sort tabs + a Filter pill on one row; the pill opens a day / time / near-[place] panel. While a filter is set the tabs grey out and results go nearest first (`_effectiveSort`) |
| `lib/pages/find_parish_near_me_page.dart` | OSM map (Map tab): every parish, clustered when zoomed out; the carousel lists what's in view and re-lists after each pan/zoom settles |
| `lib/pages/research_parish_page.dart` | Standalone search UI (debounced; name/city/zip) |
| `lib/pages/christmas_planner_page.dart` | Full-screen Christmas planner: three big buttons (Christmas Eve / Midnight Mass / Christmas Morning — names only, no dates or counts; on Dec 25 only Christmas Morning, past Masses still listed), a place row opening `showPlacePicker`, then each posted parish's times nearest first (time pills only — bulletin notes like "Children's Mass" live on the parish page's Christmas Schedule card, not here), with "Show parishes farther away" |

### Data Flow

All pages read from the global `parishService` singleton
(`lib/services/parish_service.dart`), which loads cache-then-network:

1. Instant: last-good JSON from SharedPreferences (may be stale → offline warning).
2. Authoritative: fetched from the remote `export.json`, then cached.

```dart
static const _remoteUrl =
    'https://raw.githubusercontent.com/mfgarvin/bulletin/refs/heads/main/export.json';
```

**That load happens once per process, so it is not the whole story.** A cold
start always fetches, but a phone rarely grants one — Android keeps the process
cached and iOS keeps it suspended, sometimes for weeks, and tapping the icon
*resumes* it, re-running neither `main()` nor any `initState()`. `_isLoaded`
would stay true for the life of that process and the app would serve whatever it
fetched on install. So `ParishService` is itself a `WidgetsBindingObserver`
(registered in `main()`), and on resume:

- older than `refreshInterval` (**24h**) → silent re-fetch. It never clears
  `isLoaded`, so nothing on screen falls back to a spinner, and a failed attempt
  leaves the loaded parishes untouched. `getParishes()` fires one too, without
  awaiting it. Overlapping calls share one request.
- older than `staleThreshold` (**7 days**) → `isStale`, which raises a warning
  banner on Home. Only reachable after a week of *failed* refreshes, so a
  healthy install never sees it. Note that `isUsingCachedData` answers a
  different question — "the last attempt failed" — and is silent about age.

The service is a `ChangeNotifier`; `HomePage` listens and adopts new data
mid-session. Both thresholds and the resume path are pinned by
`test/parish_refresh_test.dart`, through two `@visibleForTesting` seams (an
injectable clock and `http.Client`) — a 24-hour timer is not observable by
looking at a screen.

There is no bundled parish data asset — first launch requires a
network connection (an "Internet Required" screen handles that case). Use the local
`export.demo.json` (new shape, 189 records across 184 parishes — refreshed from
live 2026-09-13, so it carries `cancelled`) for inspection. Records outnumber parishes because a parish with
multiple worship sites gets one record each; `parish_id` is the identity, not
`name` (six names repeat across cities).

### Data Model

`Parish` (`lib/models/parish.dart`) fields:
- `name`, `address`, `city`, `zipCode`, `phone`, `website`
- `parishId` — optional unique identifier
- `massTimes`, `confTimes`, `adoration` — `List<ScheduleEntry>` (pre-parsed; nothing downstream parses schedule strings)
- `adorationIsPerpetual: bool` + `hasAdoration` getter
- `weeksOfMonth` / `excludedWeeks` on `ScheduleEntry` — monthly-ordinal
  recurrence. **Every** recurrence decision goes through
  `ScheduleEntry.occursOn(day)`, which answers dated, weekly and monthly alike;
  answering "is it on today" from `dayOfWeek` alone is wrong for these entries.
  UI that collapses entries sharing a time into one multi-day row must include
  `recurrenceKey` in its grouping key, or a First Friday Mass merges with a
  weekly one and the row claims both happen every week. The ordinal is rendered
  (`ordinalShortLabel`) only where a view asserts a *standing weekly schedule* —
  the Mass card and the A–Z list's `_groupChip` — not on the confession/adoration
  timeline card, whose rows are single upcoming occurrences already bucketed
  through `nextOccurrence`.
- `bulletinUrl`, `eventsSummary`, `imageUrl`, `contactInfo` — optional
- `latitude`, `longitude` — nullable plain floats (now present in the data)
- `lastUpdated` — parsed from the per-record `timestamp`
- `cancelled: bool` on `ScheduleEntry` — from `cancelled`, present on every
  entry since 2026-09-12, `false` unless the bulletin printed this slot's own
  time beside "NO MASS". It means *standing slot, off this week*, not deleted:
  the schedule cards keep the row and strike it through (`CancelledBadge` plus
  the reason from `notes`), while everything answering **availability** steps
  over it — `ScheduleParser.findNextOccurrence`/`minutesUntilNext` filter it,
  `currentWindowStart` refuses it so nothing is "in progress", the list page's
  day/time filters drop it, and `Parish.previewMassTime` skips past it. A view
  that wants the suspended rows asks for them: `groupByBucket(...,
  includeCancelled: true)`. It is re-derived from scratch every scraper run,
  so nothing has to expire it. **First live in the 2026-11-21 data** (34
  entries, nearly all Thanksgiving-week Thursday/Friday Masses; tests in
  `test/cancelled_schedule_test.dart`). The badge shows `notes` as the
  *reason*, but live notes on cancelled rows are usually standing annotations
  ("First Friday only", "(September–May)"), not reasons — none of the 34 had a
  real one.
- **Christmas** (`lib/utils/christmas.dart`, added 2026-11-24): a parish's
  Christmas schedule is its dated Masses on Dec 24 (from noon) and Dec 25,
  grouped **Christmas Eve** (Dec 24, 12:00–20:59), **Midnight Mass** (Dec 24
  from 21:00 through Dec 25 03:59 — what everyone calls it whether it starts
  at 10 or 12, so a `00:00` dated Dec 25 is here, not on Christmas morning)
  and **Christmas Morning** (Dec 25 from 04:00). Through Advent the parish
  page shows a "Christmas Schedule" card below the standing schedules, with a
  `ChristmasScheduleLink` under the next-Mass banner that scrolls to it, and
  Home's Looking-for row gains a fourth "Christmas" button (once
  `kChristmasPlannerMinParishes` = 10 parishes have posted; four across when
  the longest label measures into a quarter, else two rows of two). On Dec 24–25
  Home's hero card reads "Merry Christmas! Find a Christmas Mass!" (opening
  the planner, or the Mass list below the threshold), and on Dec 31–Jan 1
  "Happy New Year!", all day, over the usual weekday suggestion. The Mass
  card's 21-day "upcoming" list leaves Christmas Masses out. The card also
  lists **Advent confessions** (`adventConfessions`): dated confession
  entries from today through Dec 24, plus undated ones whose note marks them
  as seasonal ("Advent schedule (Dec 2, 9, 16, 23)") — a confession entry's
  date travels as `mass_date`, the key every entry kind is parsed with.
  `displacedOn` on
  `ScheduleEntry` (set by `displaceWeeklyOnChristmas` in `Parish.fromJson`,
  never by the exporter) makes a weekly Mass not occur on Dec 25 when the
  parish has a dated Christmas *morning* Mass (≥ 04:00), so the next-Mass banner,
  lists and planner don't offer Friday's 8:30 on Christmas. It goes through
  `occursOn`, and `nextOccurrence` scans day by day for any entry carrying it.
  Relies on bulletin-v2 **v2.5.42**: dated Masses carried forward between
  bulletins, and a Christmas Mass never dropped as a restatement of a weekly
  one. `isChristmasMass` mirrors the scraper's `_is_christmas_mass` — change
  both together (the Eve / Midnight / Morning split is the app's alone).
- `anchoredWeek` on `ScheduleEntry` — from `anchored_week` (`{weekday,
  weeks_of_month, offset_days}`): "the Thursday before the First Friday". Live
  on 6 confession entries since 2026-09-19. `occursOn` steps back to the anchor
  date and asks the ordinal question of *it*, so a Friday-the-1st month puts
  the slot in the previous month — never approximate it as `weeks_of_month:
  [1]`. Chip label "Monthly". Malformed objects fall back to weekly.
- `inviteFeedback: bool` — from `invite_feedback`; true (14 parishes as of the 2026-08-04 data) means the schedule was never machine-verified from a bulletin, so `ParishDetailPage` shows an `InviteFeedbackCard` under the next-Mass banner asking the user to confirm or correct the times. Defaults to false if the key is missing (older cached JSON).

JSON comes from the **structured** `export.json` shape:
- `schedules.mass[]`: `{day, start "HH:MM", mass_date, language, notes, cancelled}`
- `schedules.confession[]`: `{day, start, end, notes, cancelled}`
- `schedules.adoration`: `{is_perpetual, times: [{day, start, end, notes, cancelled}]}`
- plain numeric `latitude`/`longitude`, plus `bulletin_url`, `timestamp`, `invite_feedback`
- optional `weeks_of_month` / `excluded_weeks` (`int[]`, domain `1`–`5` and `-1`)
  on any schedule entry: monthly-ordinal recurrence ("First Friday", "Last
  Sunday"). Absent/null/empty all mean *every week* — the app must not
  distinguish them. **Live in the data as of 2026-09-13**: 48 entries across
  37 parishes (mass, confession and adoration alike), values `1` (36), `2`
  (8), `-1` (3), `3` (2) and `4` (1). No `excluded_weeks` in the wild yet. The
  ordinal-recurrence code paths are therefore exercised by real records now,
  not inert.
- Legacy keys (`mass_times`, `confessions`, `conf_times`, `www`, `lonlat`) are gone.

### Key Dependencies

- `flutter_map` + `latlong2` — OpenStreetMap tile rendering and coordinates
- `geolocator` + `permission_handler` — GPS location with permission handling
- `google_fonts` — Inter (body) + Cormorant Garamond (display)
- `flutter_svg` — custom Catholic icons (monstrance, confessional)
- `http` — remote parish data, feedback, liturgy API
- `shared_preferences` — favorites + caches
- `url_launcher`, `cached_network_image`, `package_info_plus`

### Theme

Global constants in `main.dart` — **warm parchment + oxblood + gold** (light) /
**true black + candlelight gold** (dark):
- `kBackgroundColor`: `#FAF6EE` (warm cream parchment) · `kBackgroundColorDark`: `#000000` (OLED black)
- `kPrimaryColor`: `#8C1F1F` (deep oxblood) · `kSecondaryColor`: `#4A2828` (deep plum)
- `kAccentGold`: `#C9A227` (ornament only) · `kAccentGoldDeep`: `#8C5A14` (text-safe) · `kAccentCandlelight`: `#D4A24A` (dark-mode accent)
- `kCardColor`: `#FFFCF4` · `kCardColorDark`: `#14100F` · `kCardBorderDark`: `#423833`
- `kConfessionViolet`: `#5E3370` (penitential violet, **background** use) · `kConfessionVioletLight`: `#C0A0DC` (dark-mode ink)
- Helpers `primaryAccentFor({isDark})` / `goldTextAccentFor({isDark})` / `violetAccentFor({isDark})` — gold is too low-contrast as text on parchment and the oxblood and violet are too low-contrast as text on black, so accent *text and icons* route through these. Mass, Confession and Adoration each have one; use them rather than a literal, or an accent authored for parchment lands at ~2:1 on the dark scaffold. The Upcoming Events card borrows the violet as a second decorative hue.
- Semantic hues, same shape: `bulletinAccentFor` (the bulletin card's red, which cannot borrow `primaryAccentFor` because that turns *gold* in dark mode) and `successAccentFor` / `warningAccentFor` / `errorAccentFor`. **No raw `Colors.red`/`green`/`orange`/`purple` remain in `lib/`** — Material's swatches were drawn for a white app bar and clear neither ground here (`Colors.purple` was 3.0:1 on the dark card, `Colors.orange` 2.1:1 on cream). Snackbars fill with these and take their ink from `onAccentFor`. `Colors.grey` survives only as decorative low-alpha fills and as `grey[600]` subtext (4.5:1 on cream); it is never ink for content, where it measures 2.6:1.
- `onAccentFor(accent)` — ink for a control *filled* with an accent. `Colors.white` is right on light-mode accents and wrong on dark-mode ones (white on candlelight gold is 2.3:1), so filled chips and buttons pick their foreground from the fill's luminance.
- `cardBorderFor({isDark})` / `cardBorderSideFor({isDark})` — a card is `kCardColorDark` on `#000000`, 1.1:1, and the light theme's drop shadow is black on black, so in dark mode the hairline **is** the card's edge. Every card decoration carries one; null / `BorderSide.none` in light mode, where the shadow does the job. The `SideFor` variant is for a card whose surface is a `Material` (it takes a `shape`, not a `border`).
- `test/dark_mode_contrast_test.dart` pins all of the above as contrast ratios — an accent that reads fine on a desk monitor and disappears on a phone is exactly what an eye misses and a number catches.

Typography: a unified scale in `lib/theme/app_text.dart`. **Inter** for body/UI,
**Cormorant Garamond** for display (app title, headings, parish names). Prefer the
`AppText` scale over inline `GoogleFonts.x(fontSize: …)`.

**`AppText.x().copyWith(fontWeight: …)` does not change the weight.**
google_fonts picks the font *file* (e.g. `Inter_700`) when the style is built,
so a `copyWith` only relabels it — `bodyLarge` (w700) "copied" to w400 still
draws bold. For a weight the scale doesn't offer, build a fresh
`GoogleFonts.inter(fontWeight: …)` (see `wordStyle` in `plan_words.dart`).

Theme choice is tri-state — `ThemeNotifier.choice` is `system` / `light` / `dark`,
persisted under `theme_choice`, and `system` resolves against the platform
brightness (with a `didChangePlatformBrightness` observer, so the app follows the
phone live). The **default is `light`** — a fresh install, and an unreadable
stored value, both land there; `system` is an opt-in from Settings.
Everything that paints still reads `themeNotifier.isDarkMode`; the
legacy `dark_mode` bool is only read for migration and written for explicit
choices.

### Text scaling

Flutter scales *text* with the accessibility font setting, but a `width: 128`
column or a `height: 176` card does not — so at 2× the text grows into a box that
didn't, and you get a name rendered one letter per line or a debug overflow
stripe. `lib/utils/layout_scale.dart` is the convention:

- `context.scaled(size, max:)` — grow a fixed dimension with the text, capped.
- `context.prefersStackedLayout` — true at ≥1.5×, meaning "these two things can
  no longer share a row". Used to stack a trailing badge under its content
  (list cards, the next-Mass banner, the address card's action) and to drop
  decoration that costs the text its width (the map card's glass chip, the Home
  greeting card's icon).
- Trailing widgets in a `Row` take their natural width and leave the rest to the
  `Expanded` beside them — cap them, or the content starves.
- `MediaQuery.withClampedTextScaling` for text that is a credit or an
  identifier rather than content (the OSM attribution, the version string).

`test/page_scaling_smoke_test.dart` pumps every screen at 1× and 2× and scrolls
it — an overflow is an exception in a test, so it fails loudly. Precise
per-widget cases live in `test/text_scaling_test.dart`.

**Any test that measures rendered text must call `loadAppFonts()` from
`test/support/test_fonts.dart` in `setUpAll`.** google_fonts registers Inter
asynchronously, so without it a measurement gets fallback metrics or Inter
metrics depending on what ran earlier in the file — the assertion becomes
order-dependent, not wrong-looking, just flaky.

Schedule day chips (Mass card and the Confession/Adoration timeline card) share
their sizing via `lib/widgets/day_chip_text.dart` so the same "Sat" is set the
same in all three cards on a parish page.

## Development Notes

### Dev Location Override

In `lib/pages/find_parish_near_me_page.dart`, a mock location is used in debug builds to bypass GPS:

```dart
const LatLng? kDevLocation = kDebugMode
    ? LatLng(41.48, -81.78)  // Lakewood, OH
    : null;
```

- In debug mode (`flutter run`): uses mock location, skips Geolocator
- In release builds: uses real GPS
- To test with different locations: change the coordinates
- To test real GPS in debug: **`--dart-define=REAL_GPS=1`** (no code edit)
- To preview the Christmas Schedule card/planner out of season:
  **`--dart-define=CHRISTMAS_NOW=2026-12-12`** (debug only; moves only the
  season decision and Home's holiday greeting — `2026-12-24` shows it — not
  schedules or countdowns)

That flag exists for the **iOS Simulator**, which only ever runs debug builds
(`IOSSimulator.supportsRuntimeMode` accepts `BuildMode.debug` alone) — without
it, every simulator run ignores Xcode's simulated location and thinks it is in
Lakewood.

This mock is the **only** behavioural difference between debug and release, so
`debugShowCheckedModeBanner` is deliberately left at its default — the DEBUG
ribbon is what distinguishes a location-mocked build on screen. Don't set it to
`false`. `tool/ios_build.sh` refuses to bless a debug IPA for the same reason.

### OSM Tile Configuration

The map uses OpenStreetMap tiles without subdomains (per OSM guidelines):
```dart
urlTemplate: "https://tile.openstreetmap.org/{z}/{x}/{y}.png"
```

Tiles are recoloured to match the theme by a `ColorFilter.matrix` on the
`TileLayer` only (never the markers): `_parchmentFilter` in light mode, and in
dark mode `_nightFilter` — invert ∘ hue-rotate 180° ∘ warm desaturation, which
is what keeps the dark map labels legible instead of dimming them into the
land. The rotation is what stops inverted Lake Erie from turning orange, and
warming it further past the current tuning is what turns the lake olive and
indistinguishable from land — the map's blue is worth more than the warmth
here. The map is also locked north-up (`InteractiveFlag.rotate` removed).

### Parish Data

Data is fetched at runtime from the remote `export.json` (184 parishes, Cleveland/Akron
area) — see Data Flow above. The **structured** shape (sample, abbreviated):
```json
{
  "name": "St. Sebastian Parish",
  "parish_id": "0689",
  "address": "476 Mull Ave",
  "city": "Akron",
  "zip_code": "44320",
  "phone": "330-836-2233",
  "website": "www.stsebastian.org",
  "latitude": 41.0915,
  "longitude": -81.5621,
  "bulletin_url": "https://…",
  "timestamp": "2026-05-20",
  "schedules": {
    "mass": [
      {"day": "sunday", "start": "09:00", "mass_date": null, "language": "en", "notes": null, "cancelled": false},
      {"day": "tuesday", "start": "08:00", "mass_date": null, "language": "en", "notes": "Fr. Trask is away", "cancelled": true}
    ],
    "confession": [
      {"day": "tuesday", "start": "19:00", "end": "19:30", "notes": null}
    ],
    "adoration": {"is_perpetual": false, "times": [
      {"day": "tuesday", "start": "08:30", "end": "19:40", "notes": null}
    ]}
  }
}
```

**Note:** Coordinates are now present in the data (`latitude`/`longitude` as plain floats),
so the map and distance-based sorting work. The full structured shape and migration notes
live in `EXPORT_SHAPE_CHANGES.md` **in the scraper repo** (`../bulletin-v2`) — that copy is
authoritative; `export.demo.json` is a local copy of the data for inspection.

## Two machines (Linux + macOS)

Work is split across a Linux dev box and a Mac. **If a tool other than Xcode can
do it, it happens on Linux** — Dart, tests, Android builds, `tool/release.sh`,
the worker, the site, and text-level iOS config (`Info.plist`, bundle IDs, the
build-number script) are all plain files.

**macOS is for iOS only**: Xcode UI changes (signing team, capabilities),
Simulator/device testing, and archiving/uploading. **Never run
`tool/release.sh` on the Mac** — versions are bumped and tagged in one place, on
Linux, or the two checkouts race the tag.

**There is no CocoaPods here.** Flutter 3.47.0 moved plugin registration to
Swift Package Manager, so `ios/Podfile`/`Podfile.lock` do not exist and never
will; the plugins link via a regenerated, gitignored local package at
`ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage`. See
[`docs/ios-testflight.md`](docs/ios-testflight.md) ("No Podfile, by design").

Protocol: `main` only, one machine at a time, `git pull --rebase` before
starting, commit and push before switching. Xcode rewrites `project.pbxproj`
just by opening the project — commit that churn on its own, never mixed into
Dart work. Keep Flutter versions in step across machines — both are pinned at **3.47.0**
(Linux runs a git clone at that tag in `~/development/flutter`, not the snap,
whose stable channel stalled at 3.38.5).

iOS builds go through **`tool/ios_build.sh`**, which strips the pubspec's
prerelease suffix because `CFBundleShortVersionString` must be purely numeric —
Apple rejects `1.0.0-beta.7`. The beta identity rides on the build number
instead, which is all TestFlight requires to increase. Bundle ID is
`app.parishfinder` (permanent once the App Store Connect record exists).
Full runbook: [`docs/ios-testflight.md`](docs/ios-testflight.md).

## Change History

Dated session-by-session change logs have been moved out of this file to keep it lean (it loads into context every session). See [`docs/session-history.md`](docs/session-history.md) for the full chronological record, including the `Future Enhancements` notes.

A few non-obvious facts from that history worth keeping in view here:

- **Schedule data is fully structured** (no regex string parsing). `Parish.massTimes`/`confTimes`/`adoration` are `List<ScheduleEntry>` built from `schedules.*` in the remote `export.json`. See `lib/utils/schedule_parser.dart`.
- **Liturgy tile** uses an offline Computus baseline (`LiturgicalService.localToday`) plus best-effort enrichment from calapi.inadiutorium.cz, which is reachable only over **plain HTTP** (its IPv4 refuses 443); Android cleartext is scoped to that domain in `res/xml/network_security_config.xml`.
- **Feedback Worker** (`worker/`) is **deployed** to Cloudflare at `https://api.parishfinder.app` (D1-backed; account per `wrangler whoami`) — on our own zone, so zone-scoped WAF/rate-limiting rules can reach it. The old `introibo-feedback.mfgarvin.workers.dev` route was **retired 2026-08-02** (`workers_dev = false`); pre-beta.1 APKs pointing there can no longer submit. `/admin*` is behind **Cloudflare Access** (one-time PIN), with the Worker's Basic Auth kept as defence in depth. The Worker/D1 keep the old `introibo-feedback` name on purpose. `lib/config/feedback_endpoint.dart` defaults to `https://api.parishfinder.app/feedback`, so submissions are live; override per-build with `--dart-define=FEEDBACK_ENDPOINT=…`. Redeploy/inspect via `worker/README.md` (`wrangler deploy`, `wrangler d1 execute …`).
- **Feedback monitoring**: the Worker now serves a Basic-Auth admin dashboard at `/admin` (secret `ADMIN_PASSWORD`) and posts a **daily Discord digest** via `scheduled()` on a `[triggers] crons = ["0 12 * * *"]` Cron Trigger (~8am ET) to the `DISCORD_WEBHOOK_URL` secret (optional `DASHBOARD_URL` link). Trigger manually with `POST /admin/digest`. `worker/logs.sh` remains a CLI viewer but needs local `wrangler login`. Secrets are **not** in git — set via `wrangler secret put` before the digest/dashboard work.
- **Coverage / "you're outside the diocese"**: decided by a point-in-polygon test
  against `assets/data/diocese_boundary.json` (`lib/services/diocese_boundary.dart`,
  preloaded in `main()`), not by distance. The asset is **generated** by
  `tool/gen_diocese_boundary.py` from US Census county boundaries — never
  hand-edit it. The diocese is eight counties: Ashland, Cuyahoga, Geauga, Lake,
  Lorain, Medina, Summit, Wayne (Ashtabula and Portage are **Youngstown**). The
  old "nearest parish > 60 miles" rule survives only as a fallback if the asset
  fails to load, and no radius can do this job: Kent is five miles from our Stow
  parishes and belongs to Youngstown, while rural Ashland County is 25 miles from
  anything we list — the same distance as Sandusky, which is Toledo.
  `test/diocese_boundary_test.dart` pins one town per county plus the neighbours.

- **Favorites/"Home Parishes"**: the user-facing label is "home parishes" but the SharedPreferences key (`favorite_parishes`) and class names (`FavoritesManager`/`FavoritesPage`) were deliberately left unchanged to preserve existing saves.
- **Versioning**: semver lives in `pubspec.yaml` and is bumped by **`tool/release.sh`** (`beta` / `release` / `patch` / `minor` / `major` / `show`), which rewrites the version, commits, and tags `vX.Y.Z`. Never hand-edit the version line.
- **Build number** is git-derived (`git rev-list --count HEAD`) on both platforms: Android via `gitBuildNumber` in `android/app/build.gradle`; iOS via a "Set Build Number From Git" Xcode Run Script phase that rewrites `CFBundleVersion` (in `ios/Runner.xcodeproj/project.pbxproj`, **verified on a Mac 2026-09-13** — it produced build 155 for the App Store submission). The pubspec `+N` is a committed *floor* (kept in step with the commit count by `tool/release.sh`) — builds take `max(commit count, floor)`, so a rewritten history can't lower the number. **Release** builds with no usable git hard-fail rather than fall back; debug builds still fall back to the floor.
- **iOS cleartext**: the liturgy API's plain-HTTP exception is scoped in `ios/Runner/Info.plist` via `NSAppTransportSecurity → NSExceptionDomains` (`calapi.inadiutorium.cz`), mirroring the Android `network_security_config.xml`. Location usage strings are also present. Bundle id, signing and app icons are all done. Apple ID `6803622742`. Shipped from a Mac: **1.0.0 (build 155)** live 2026-09-18, **1.1.0 (build 171)** published 2026-10-03, **1.2.1** to follow from tag `v1.2.1` (Dec 2026) — see [`docs/ios-testflight.md`](docs/ios-testflight.md) ("Shipping an update") for the update path, which is shorter than a first submission.
- **1.1.0** (tag `v1.1.0` on `8359ead`) is **public on both stores**: Play production as versionCode 171 (promoted from internal testing; confirmed by 2026-10-16), and iOS build 171 published 2026-10-03. `tool/release.sh` refuses untracked files, and `docs/feature-ideas.md` is deliberately untracked — move it aside for the bump.
- **1.2.1** (tag `v1.2.1` on `dddb7b0`, versionCode **180**) is the Christmas release: submitted to Play production 2026-12-12, iOS to follow. The iOS build number is the commit count of whatever the Mac archives, so archiving `main` after a docs commit gives a higher number than Android's 180 — harmless (Apple only needs it to increase), but don't mistake it for a different release. **`v1.2.0` (build 178) is a dead tag** — built and pushed, never shipped; the planner's note lines were dropped before upload and the fix went out as 1.2.1. A sideload APK from `--split-per-abi` carries an ABI-offset versionCode (arm64 = 2000 + build, e.g. 2180), so a phone holding one will refuse the store's 180 as a downgrade — uninstall it after device testing.
