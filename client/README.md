# Wise client

The Wise client is a Flutter application for Android and Windows. It is
the reading application: it holds the local library, opens PDF and EPUB books,
remembers reading progress, stores bookmarks and highlights with notes, records
local reading sessions, shows local statistics and keeps a local-first Settings
screen. This version contains the application shell, navigation, design tokens,
the monochrome theme, the Sisyphus brand marks/icons/splash, the bundled
typefaces, the local library, both readers, reading time tracking, the
Statistics dashboard and Settings, aligned with the design reference.
Wise works locally by default: no server is required for the library, readers,
reading time tracking, statistics or settings. Sync with an optional server
arrives in later stages.

## Requirements

- Flutter 3.50.2 stable, with Dart 3.14.2. Any later stable Flutter release
  should work.
- Android SDK with a device or emulator for Android builds.
- For Windows builds: a Windows host with Visual Studio 2022 and the **Desktop
  development with C++** workload. Windows builds of pdfrx also require
  **Developer Mode** so the native build can create symbolic links.
- For the EPUB WebView on Windows: the **WebView2 runtime** must be installed
  and the **NuGet CLI** (`nuget`) must be available on `PATH`. The
  `flutter_inappwebview_windows` plugin installs its native dependencies with
  NuGet during the CMake build.
- On Linux, `pdfrx` builds native PDFium assets. Clang must be installed before
  running the tests or an Android build.

Linux is the development host used to write this project. It is not a supported
client target. Android builds and widget tests run on Linux; the Windows
project is generated and kept buildable but must be compiled on Windows.

## Install and run

From the repository root:

```sh
cd client
flutter pub get
flutter analyze
flutter test
```

To run on an Android device or emulator:

```sh
flutter devices
flutter run -d <device-id>
```

To produce a debug Android build:

```sh
flutter build apk --debug
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

## Windows

On a Windows machine with Visual Studio installed:

```sh
cd client
flutter pub get
flutter build windows
flutter run -d windows
```

The `windows/` project is committed. It cannot be compiled on the Linux
development host, so the Windows debug build is verified on a Windows machine.

To package the release build into a single Windows installer with Inno Setup 6:

```sh
flutter build windows --release
iscc windows\installer\wise.iss
```

The installer is written to `build\windows\installer\Wise-Setup.exe` and
installs Wise with Start Menu and desktop shortcuts.

## Application shell

- Library, Reading, Statistics and Settings are the four top-level sections.
- No numeric `01`–`04` section indices are rendered next to titles, navigation
  items, top bars or headers anywhere in the client.
- Below 720 logical pixels wide, the shell uses a bottom navigation bar with
  crisp monochrome line icons and a 2 px white indicator bar above the active
  tab.
- At 720 logical pixels and wider, a 236 px custom sidebar rail replaces the
  former boxed `W` placeholder: it shows `WiseMark`, `WISE` and the boulder-`o`
  `ONE MORE PAGE.` tagline, four sharp nav rows with inverted white active
  fill and live local counts (books, reading percent, 30-day time) that hide
  when zero.
- There is no persistent `WISE / SECTION` breadcrumb top bar. Screen content
  starts directly under the system status bar safe area so it never overlaps
  battery, network or notification icons. No fake sync card, device list, ping
  or `Sync now` action is present; those belong to stage 800.
- The selected section is preserved by an indexed navigation shell, so moving
  between sections does not reset their state.
- The application uses the dark monochrome chrome. Book reading surfaces use
  their own Night, Light and Sepia themes while the chrome stays monochrome.
- The chrome uses IBM Plex Mono and book titles use Literata.

## Brand assets and design system

- Android launcher icons use the Sisyphus exports from `design/brand/icons/png/`
  for every density, plus `mipmap-anydpi-v26/ic_launcher.xml` with adaptive
  background, foreground and Android 13 monochrome layers. The launch screen is
  solid `#000000` with the centered stencil mark in both day and night themes,
  with no white flash, and the app opens directly into the Library with no
  in-app splash delay. Android 12+ keeps the system splash with the
  `ONE MORE PAGE.` branding label. Windows uses `design/brand/icons/wise.ico`
  and a black window background brush.
- `lib/design/brand_marks.dart` provides `WiseMark` (primary multi-tone mark),
  `WiseStencilMark` (one-colour stencil for empty states and About) and
  `WiseWordmark`, all drawn with `CustomPainter` without `flutter_svg`.
- `lib/design/wise_icons.dart` ports all 44 icons from `design/custom_icons/`
  into `WiseIcons` / `WiseIcon` (`CustomPainter`, no extra dependency). Chrome,
  shell and reader icons use this set; the Library All, To read and Reading
  status glyphs and the Import plus keep their previous Material icons.
- `lib/design/sisyphus_motifs.dart` provides the restrained boulder-as-`o`
  `BoulderText` / `BoulderTagline` (with full readable semantics), `SlopeRule`,
  `SlopePatternBackdrop` for empty states and `SlopeProgressBar` for Continue
  cards. Motion respects `MediaQuery.disableAnimations`.
- Tokens add `stone`, `sepia`, `space64`, `space96`, `space128`, `AppMotion`
  durations/easing, aligned `h2`/`h3` sizes and a `displayHero` helper.
- The Statistics screen adds the Sisyphus `JourneySlopeChart`: a quiet
  monochrome climb line derived from real daily durations, with a boulder at
  the latest point and a readable summary semantic label.

## Typefaces

The design reference ships WOFF2 files for the web prototype. Flutter needs
TrueType or OpenType files, so the application bundles the original TTF
releases of the same families instead of converting the web files. Both
families are licensed under the SIL Open Font License 1.1.

| Family | Files | Licence |
| --- | --- | --- |
| IBM Plex Mono | `assets/fonts/IBMPlexMono-Regular.ttf`, `IBMPlexMono-Medium.ttf`, `IBMPlexMono-SemiBold.ttf` | `assets/fonts/licenses/OFL-IBM-Plex-Mono.txt` |
| Literata | `assets/fonts/Literata-Regular.ttf`, `Literata-Italic.ttf` | `assets/fonts/licenses/OFL-Literata.txt` |

The files come from the official repositories: `IBM/plex` for IBM Plex Mono
and `googlefonts/literata` for Literata. The licence files are kept in the
repository for reference; Flutter does not bundle them as application assets.
IBM Plex Mono is the chrome typeface. Literata is used for book titles, cover
typography and the EPUB reading surface.

## Local database

The local library is stored in SQLite through Drift. The database file is
`wise.sqlite` in the application support directory (`getApplicationSupportDirectory()`),
never in Documents. Foreign keys are enabled when the database opens.

Tables:

- `books`: the library record, including title, subtitle, description, format,
  file hash, size, page count, status, rating, timestamps, tombstone and the
  relative book and cover paths.
- `authors`: unique authors shared between books.
- `book_authors`: ordered links between books and authors.
- `reading_progress`: one active position per book, with a JSON locator (a
  `PdfLocator` or an `EpubLocator`), a percent clamped from 0 through 1,
  timestamps, tombstone and nullable device identifier.
- `bookmarks`: saved reading locators with an optional label, ordered by sort
  index (the PDF page number) and creation time.
- `highlights`: saved locators with normalized rectangles, a wire colour
  (`yellow`, `green`, `blue`, `pink`), an optional note and a text snapshot.
- `reader_preferences`: one optional row (`id = 1`) with `font_size`,
  `line_height`, a wire margin (`narrow`, `standard`, `wide`), a wire theme
  (`night`, `light`, `sepia`) and `updated_at`. Defaults are returned when the
  row is absent; no default row is inserted by the migration.
- `reading_sessions`: append-only measured reading segments with `id`, `book_id`
  (foreign key to `books.id`), UTC `started_at` and `ended_at`,
  `duration_seconds`, UTC `created_at` and `updated_at`, nullable `deleted_at`
  and nullable `device_id`. Indexes cover `book_id` (`reading_sessions_book`)
  and `started_at` (`reading_sessions_started`).
- `app_settings`: one optional row (`id = 1`) with nullable `server_url` and
  UTC `updated_at`. The row stores the normalized optional server address or
  null for local-only mode. No default row is inserted when the database is
  created or migrated; `AppSettingsRepository` returns `AppSettings.defaults`
  until the first save.

Book and cover paths in the database are relative to the application support
directory, so moving the application container does not break the library.
Reading statuses are stored with their wire values (`to_read`, `reading`,
`finished`, `paused`, `abandoned`). Date-time values are stored as ISO 8601
text in UTC. Reader colour values are stored with their wire names.

The schema is version 5. Version 1 databases upgrade in place through versions
2, 3, 4 and 5 without losing their books, authors, links, reader rows or
sessions; the version 2 to 3 migration creates `reader_preferences` without
inserting a default row, the version 3 to 4 migration creates
`reading_sessions` and its indexes, and the version 4 to 5 migration creates
`app_settings` without inserting a row. A later stage that changes a table must
bump `schemaVersion` and add a migration to the `MigrationStrategy` in
`lib/core/database/app_database.dart`; installed databases are migrated in
place, never recreated.

Reading sessions use UUID version 4 identifiers, UTC timestamps and a nullable
`deviceId` that stays empty until sync exists. Sessions are append-only:
completed rows are never updated or tombstoned in this stage. A segment that
crosses local midnight is split into one row per local calendar day at the
midnight boundary, and each row's duration is the whole seconds in that part
floored, never rounded up. Removing a book still tombstones its progress,
bookmarks and highlights, but its session history stays in storage under the
kept book row so future per-book totals can use the stored title.

### Reading data conventions

- Page numbers are one-based everywhere: in the database, locators, interfaces
  and page labels.
- Normalized values use the top-left corner of the rendered page as the
  origin. X grows to the right and Y grows down, and values are clamped to 0
  through 1.
- PDF locators are JSON objects with the contract fields `kind: "pdf"`,
  `page`, `offset_x`, `offset_y`, `zoom` and an optional `rects` array of
  `{x, y, width, height}` objects. Empty rectangles are omitted.
- EPUB locators are JSON objects with the contract fields `kind: "epub"`,
  `cfi`, an optional `cfi_range`, `chapter_index` and `scroll_offset`.
  `cfi` is a required canonical CFI string starting with `epubcfi(`; it is a
  collapsed CFI at the start of the visible range for progress and bookmarks,
  or the collapsed highlight start. `cfi_range` is present only for highlights
  and holds the full selected CFI range. `chapter_index` is the zero-based
  spine section index, and `sortIndex` is `chapter_index`.
  `scroll_offset` is a finite non-negative number in CSS pixels; the paginated
  EPUB reader uses `0`. `cfi_range` is omitted when null.
- `HighlightDraft.isEmpty` treats a PDF draft with no rectangles as empty and
  an EPUB draft with no `cfi_range` as empty.
- Reading progress is a single row per book. For PDFs, `percent` is
  `page / pageCount`, clamped to 0 through 1. EPUB progress uses the engine's
  overall book fraction, clamped to 0 through 1; EPUB has no page count.
- Every reader row has a UUID version 4 identifier, UTC timestamps and a
  nullable tombstone. `deviceId` stays null until sync exists. Deleting a
  bookmark or highlight sets `deletedAt`; removing a book tombstones its
  progress, bookmarks and highlights in the same transaction as the book.

Generated Drift code lives next to the schema and is committed. After changing
a table or converter, regenerate it:

```sh
cd client
dart run build_runner build
```

`build.yaml` configures Drift to store date-time values as ISO 8601 text.

## Book files

The application stores imported files under the application support directory:

```text
<application support>/
  wise.sqlite          local library database
  books/<hash>.<ext>   imported PDF and EPUB files
  covers/<book id>.jpg cover images, when a book has one
  imports/             temporary files used while importing
```

Only PDF and EPUB files are accepted; every other extension is rejected with a
message. Importing copies the selected file into application storage while it
computes the SHA-256 hash and byte count, so the book is never loaded into
memory as a whole. The final book file is named after its lowercase hash. If a
file with the same hash and format is already active in the library, the import
is reported as a duplicate and the existing book is reused. A duplicate import
leaves no second record and no leftover temporary file.

Book files and covers stay on the device. The server, when it is added, receives
metadata only. The database stores paths relative to the application support
directory; use `BookStorage.resolve` to turn one into a `File`. Removing a book
soft-deletes its row and deletes its local book file and cover.

### Metadata and covers

The import pipeline reads the best metadata the file provides:

- PDF: `dart_pdf_reader` reads the information dictionary (`Title`, `Author`,
  `Subject`, `Keywords`) and the page tree. `pdfrx` renders the first page at
  600 pixels wide and encodes a JPEG cover at quality 85. When the title is
  empty or looks like a file name, the file name is used. The author string is
  kept as one author. When `Subject` is empty, `Keywords` is used as the
  description.
- EPUB: `epub_core` reads the title, creators, description and embedded cover
  in a background isolate. HTML markup is stripped from the description.
  Creators keep their document order. Covers are decoded with `image`, resized
  so the long edge is at most 1200 pixels, and encoded as JPEG at quality 85
  (PNG when the image has transparency). EPUB is reflowable, so its page count
  and word count stay empty.
- Missing covers are allowed. The library shows a monochrome fallback cover
  widget instead of a broken image.

An encrypted or password-protected PDF, a corrupt PDF, and a DRM-protected or
corrupt EPUB are reported as failed imports with a clear message. They never
create a broken library record. PDF metadata varies between producers, so a
missing title falls back to the file name and a missing author leaves the author
list empty.

The cover is stored as `covers/<book id>.jpg` or `covers/<book id>.png`. Cover
bytes are never stored in SQLite. The first page is the PDF cover; an EPUB cover
comes from its manifest. Books without a cover keep an empty `coverPath`.

## Library screen

The Library section is the real shelf:

- The solid white `+ Import` action is available from the page header and from
  the empty state.
- The header shows live local `In progress` and `Finished` counts on wide
  windows. No filler description is rendered; the section opens directly on
  the canvas with a hairline divider.
- Search matches titles, subtitles and author names, case-insensitively. The
  search field stays focused while results update, and clearing it restores the
  shelf.
- Filter chips use solid white selected fill with ink text and transparent
  outlined unselected states, with uppercase labels and live counts. Sort is a
  compact sharp dropdown (`Sort: Recently read ▾`) for Recent, Title and Author.
  On compact screens the search field and sort icon share one row and the filter
  chips use a shorter single scrolling row, reclaiming vertical space on phones
  while wide desktop keeps the fuller layout.
- When the last opened book exists and no search is active, a bordered
  `Continue Reading` hero card sits above the shelf with cover, percentage,
  title, author, `SlopeProgressBar` and Resume action. The Reading section
  reuses the same card. On both phones and desktop, scrolling down smoothly
  compacts the Library card into a slim resume bar to free space for books;
  returning to the top expands it again.
- Book cards show their format tag, status/percent line and a thin 2 px
  reading-progress bar backed by the real stored progress. Grid cards keep the
  cover rule and clean typography below without a box around the whole card.
- Missing covers use `FallbackBookCover` with ten deterministic monochrome
  variants (`moon`, `stamp`, `lines`, `grid`, `rings`, `slope`, `type`, `paper`,
  `indexCard`, `bars`) selected stably from the book identifier. Light paper
  variants use ink text; dark variants keep paper text.
- Below 720 logical pixels the shelf is a one-column list with 72 by 108 cover
  thumbnails. From 720 to 1099 it is a four-column grid; at 1100 and wider it is
  a six-column grid. The grids scroll lazily and keep a 2:3 cover.
- The empty, no-results, loading and database-error states each have terse
  copy. Empty states show the stencil mark over a quiet slope backdrop and omit
  redundant footnotes.

`FallbackBookCover` draws monochrome cover artwork with a `CustomPainter` and
places the title in Literata and the author in IBM Plex Mono.

## Book details

Tapping a shelf card opens `/library/<book id>` inside the Library branch, so
the Library navigation item stays selected and going back returns to the same
search, sort and status filter. An unknown or removed identifier shows a
not-found state with a back action instead of crashing.

The details screen shows a crisp kicker (`EPUB / 42 PP / READING`), the cover,
title, subtitle, authors, inline tag pills for format, file size, page count
and a solid progress badge, plus a thin progress strip directly above the
full-width solid `Read` / `Continue reading` action. Status controls use sharp
inverted chips; rating 1–5 and removal stay local.

The live `Notes & highlights` preview reads SQLite highlights for the book and
shows each quote with a colored vertical accent bar, optional note and page or
chapter label; an empty list shows `No highlights yet.` without inventing
content. Removing a book opens a tightened confirmation (`Deletes the local
file and cover. This cannot be undone.`), tombstones its reader rows and
deletes its local files.

## PDF reader

PDF books open at `/reader/<book id>` outside the application shell, so the
bottom navigation bar and navigation rail are hidden while reading. The reader
renders pages with pdfrx, remembers the page, normalized offset and zoom, shows
`Read` or `Continue reading` on Book details, and resumes the last opened PDF
from the Reading section.

### Progress and continue reading

Opening a PDF from Book details calls `BookRepository.markOpened`; a `to_read`
or `paused` book becomes `reading` with a start date. The saved locator is
loaded before the viewer starts, and its page is passed as the initial page so
page 1 does not flash before the saved offset and zoom are restored. If the
saved page is outside the current document it is clamped; invalid progress is
ignored and the reader starts at page 1.

Position changes are saved to SQLite after a 500 millisecond debounce, and also
on page changes, interaction end, the app leaving the foreground, going back
and disposing the reader. Writes never block reading; a failed write keeps the
latest position in memory and retries on the next change. The bottom bar shows
the current page and progress percentage. Book details offers Read or Continue
reading based on whether progress exists, and the Reading section shows the
last opened PDF with its cover, progress bar, percentage and Continue action.

### Page navigation, zoom and fit

The bottom bar offers previous and next page actions, a page label that opens a
validated jump-to-page dialog, a page slider that commits when the drag ends,
and a progress percentage. A PDF with one page or no page count hides the page
actions and slider. Zoom in, zoom out, the current zoom percentage, and the three
fit modes — Fit width, Fit page and Actual size — are shown inline on wide
windows. On compact widths they live in the View menu so the bottom bar does not
overflow. Fit width maps to pdfrx's fill mode, Fit page to fit, and Actual size
to none.

### Contents and search

Top bar actions open the shared reader panel. At 720 logical pixels and wider
the panel is a fixed 340 pixel side panel beside the viewer; below 720 it opens
as a modal bottom sheet with a drag handle and a close action. Tapping the active
top bar action closes the panel; tapping another action switches to that tab.
The panel keeps the current page when it opens or closes.

- **Contents** loads the document outline once per open document, shows nested
  entries with indentation and expand/collapse controls, jumps to entries with a
  destination and disables entries without one. A PDF without an outline shows a
  deliberate empty message.
- **Search** debounces typed queries by 250 milliseconds, searches
  case-insensitively, shows the current match and total (`3 / 17`), moves
  through matches with next and previous that wrap at the ends, and shows the
  page being scanned. Clearing the field or closing the panel clears the
  matches and removes the painted search highlights. Search matches use the
  reserved reading highlight yellow, with a stronger yellow for the active
  match.

PDF search, selection and highlights require the PDF's text layer. A scanned
PDF without OCR shows a clear unavailable-text message instead of failing, and
OCR is out of scope.

### Bookmarks

The Bookmarks tab in the reader panel has an Add bookmark action that saves the
current reading locator, including the page, normalized offset and zoom. A
bookmark without a label is shown as `Page N`; the label can be edited or cleared
from the bookmark's edit dialog. The list is ordered by page and creation time
and the top bar action shows the active bookmark count.

Tapping a bookmark restores its locator through the document controller,
clamping a page that no longer exists. On compact widths the bottom sheet
closes after a jump; on wide windows the side panel stays open. Deleting a
bookmark asks for confirmation, then soft-deletes the row by setting its
tombstone; it is never physically removed. Removing the book from the library
tombstones its bookmarks in the same transaction as the book row.

### Highlights and notes

Selecting text in a PDF shows a Highlight action in the reader chrome and adds a
Highlight item to the PDF text selection context menu while keeping the copy
action available. The action opens a sheet with a preview of the selected text,
four colors (yellow, green, blue and pink from the reading palette), an optional
multiline note, Cancel and Save. A selection that crosses pages is stored as one
highlight per page in a single transaction; each row keeps a text snapshot and
anchored normalized page rectangles.

Highlights are painted over the page from their normalized rectangles, so they
stay over the same words when the page is zoomed, panned or resized. Search
matches paint above highlights. A highlight whose page no longer exists is
ignored when painting and kept in storage. With no text selection active, a
single tap on a painted highlight opens the editor. Editing changes only the
color and note; the text snapshot and locator stay fixed. Deleting a highlight
asks for confirmation and soft-deletes it by setting its tombstone. The
Highlights tab lists active highlights with their color mark, page, excerpt and
note, and the top bar action shows the active highlight count.

Highlights need a selectable text layer. A scanned PDF shows a clear message
that highlights require selectable text; OCR is not available. Removing a book
tombstones its highlights in the same transaction as the book row.

### EPUB highlights and notes

An EPUB highlight anchors to a full CFI range from the rendered section text.
The stored `EpubLocator` keeps the collapsed start CFI, the full CFI range, the
zero-based section index and `scroll_offset: 0`, together with the selected
text snapshot, one of the four design colours and an optional note. Selecting
text in an EPUB shows the same selection hint as a PDF with the selected
character count, Clear and Highlight actions. The Highlight action opens the
shared sheet with the selection preview, four colours, an optional note, Cancel
and Save; saving writes the row and clears the engine selection, while
cancelling clears the selection without writing. A failed write keeps the sheet
open with its error message and leaves the selection and engine annotations
unchanged.

An EPUB selection must fit in one rendered section. A selection that cannot be
represented as one range across sections is rejected with a clear message and
never stored as a partial highlight; empty text, empty ranges and invalid CFIs
are ignored. The engine draws stored highlights through the foliate overlay
highlight style with the design palette and a theme-appropriate opacity. Search
matches are temporary engine annotations and user highlights are persistent
annotations loaded from SQLite; they coexist, and clearing search leaves user
highlights in place. Highlight annotations are re-sent to the engine after the
book becomes ready, when typography, line height, margins or themes reflow the
text, and on restart, so a highlight returns to the same words. Tapping a
highlight in the engine opens the same editor as the PDF reader; editing
changes only the colour and note in SQLite and updates the engine without
reopening the book. Deleting asks for confirmation, soft-deletes the row and
removes the annotation from the engine. The Highlights panel uses the shared
location labels (`Page N` for PDFs, `Chapter N` for EPUBs) and the shared
highlight colour helper for both formats.

EPUB highlights and notes are local-only and are not synced in this stage. OCR,
area highlights, image highlights, handwriting and cross-section highlights are
out of scope.

## EPUB engine host and document controller

The EPUB engine decision process, approved status and platform results are recorded in
[`docs/epub_engine_decision.md`](docs/epub_engine_decision.md). The preferred
engine is `flutter_inappwebview` 6.1.5 with a pinned vendored `foliate-js`
commit `78914aef4466eb960965702401634c2cb348e9b1` under
`assets/epub_reader/vendor/foliate/`. The foliate-js MIT licence and the
zip.js BSD-3-Clause licence are kept beside the vendored files. Engine assets
are never loaded from a CDN.

The production engine host is split across three layers:

- `EpubEngineServer` serves the loopback bridge page, a fixed allowlist of
  engine assets, the bundled Literata fonts and one open EPUB under a fresh
  random token per opened book. It rejects unknown paths, wrong tokens and
  path traversal, does not log the token, and closes its socket on dispose.
- `EpubEngineBridge` defines the typed JSON commands and events without owning
  a widget. `WebViewEpubEngineBridge` attaches the `InAppWebView`, registers
  the `wiseEpubBridge` JavaScript handler, queues commands until the page is
  ready, maps ready/relocated/error/closed payloads to typed models, and
  ignores malformed payloads.
- `EpubDocumentController` implements `ReaderDocumentController`,
  `EpubReaderControls` and `ReaderPositionCommitNotifier` over the bridge.
  `EpubReaderSurface` hosts the WebView with navigation and network blocking,
  zoom/scrolling disabled, and quiet loading plus retry/back error states.

The temporary debug-only spike screen was removed when the production reader
shell and EPUB reader were wired. The fixtures `test/fixtures/reader.epub` and
`test/fixtures/scripted.epub` exercise paginated EPUB 3 reading and script
blocking.

### Loopback host and security rules

- `EpubSpikeServer` binds `127.0.0.1` on port 0, generates a fresh random token
  per opened book, and serves only an allowlist of engine assets and fonts
  under `/assets/` plus the single open book under `/book/<token>`. The bridge
  page is `/reader/<token>`. Unknown paths and wrong tokens return 404, path
  traversal is rejected, tokens are never logged, and the listener closes when
  the screen or host disposes.
- The bridge page has a restrictive content security policy; the WebView blocks
  navigation and resource requests outside the loopback origin, disables file
  and content access, browser zoom and WebView scrolling, and leaves JavaScript
  enabled only for the bridge and engine. Book scripts are stripped from
  section HTML, script manifest items are rejected, and each section gets a
  `script-src 'none'` CSP. The scripted fixture must not change its visible
  text or emit the `scriptExecuted` alarm.
- Android allows cleartext only for `127.0.0.1` and `localhost` through
  `android/app/src/main/res/xml/network_security_config.xml`; its base config
  denies cleartext globally. No global `usesCleartextTraffic` exception is
  used. The `INTERNET` permission is present for the loopback socket.
- The pinned `flutter_inappwebview` 6.1.5 Android plugin needs
  `android.r8.proguardAndroidTxt.disallowed=false` in
  `android/gradle.properties` with the current Android Gradle Plugin; remove
  that workaround when the plugin updates its ProGuard default file.

### Bridge protocol

`assets/epub_reader/index.html` loads `bridge.js` and `bridge.css`. Dart sends
JSON commands by evaluating `window.wiseEpubBridge.receive(<json string>)`;
the page queues commands and emits JSON events through the
`wiseEpubBridge` JavaScript handler. Commands are `ping`, `open`, `getToc`,
`goTo`, `goToSearchResult`, `next`, `previous`, `goToFraction`, `deselect`,
`setAnnotations`, `addDebugHighlight`, `removeDebugHighlight`, `search`,
`clearSearch`, `style` (alias `setStyle`) and `close`. Events are `pageReady`,
`ready`, `relocated`, `selection`, `selectionRejected`, `searchStarted`,
`searchProgress`, `searchResults`, `searchComplete`, `searchCleared`, `toc`,
`annotationTap`, `blockedNavigation`, `error` and `closed`. `setAnnotations`
replaces the persistent user highlight annotations for the open book while
leaving search annotations untouched; `deselect` clears the rendered selection
and emits an empty selection event. `selection` reports the selected text,
collapsed start CFI, full CFI range and section index; a selection that crosses
a section boundary emits `selectionRejected` with a message instead of a
partial range. `annotationTap` reports the tapped annotation id, CFI range,
colour and section index so the reader can open the matching stored highlight.
The full payload shapes are in the engine decision document. The engine
reports a collapsed CFI at the start of the visible text, the overall fraction, the zero-based section index and the
current chapter label. The spike applies typography and Night/Light/Sepia
themes only to book content; the Flutter chrome stays monochrome. It serves
the bundled Literata regular and italic fonts from `assets/fonts/` through the
loopback host.

### Typography, themes and reading preferences

EPUB reading preferences are local-only and persist in `reader_preferences`
across reader restarts; they are shared by all EPUB books on the device and
are not synced in this stage. The defaults on both Android and Windows are
Literata at 19 pixels, line height 1.85, standard margins and the Night theme.
The Style action and Style panel appear for EPUB books only; PDF books do not
read or apply EPUB preferences.

The Style panel applies changes immediately without a Save button and saves
each change through `ReaderPreferencesRepository`; a failed write keeps the
last applied setting in memory and shows a quiet message. Font size steps by
1 from 14 to 28 pixels; line height steps by 0.05 from 1.3 to 2.2; margins
offer Narrow, Standard and Wide; themes offer Night, Light and Sepia with a
visible swatch and selected state. The bundled Literata regular and italic
TTFs from `assets/fonts/` are served through the loopback host and used as the
book-content typeface; no remote font is requested. The theme colours only
affect book content, while the Flutter chrome stays monochrome:

| Theme | Background | Text | Muted | Line | Link |
| --- | --- | --- | --- | --- | --- |
| Night | `#0A0A0A` | `#E8E4D8` | `#8A8A8A` | `#262626` | `#8A8A8A` |
| Light | `#FFFFFF` | `#111111` | `#6F6F6F` | `#D8D8D8` | `#6F6F6F` |
| Sepia | `#F3E9D6` | `#2A2118` | `#7B6A54` | `#D8C7AA` | `#7B6A54` |

### Current status

Stage 500 is complete. The client has the local library, PDF and EPUB readers,
progress, bookmarks, highlights, reading preferences, honest local reading
sessions with local-midnight splitting, the Statistics dashboard with 7, 30 and
90 day ranges, and a local-first Settings screen with an optional stored Render
address. The database schema is version 5 with `reading_sessions` and
`app_settings`. The EPUB engine gate remains approved from stage 400: the spike
passed on a fresh Android 36 emulator and on Windows using Visual Studio Build
Tools 2022, NuGet CLI, Developer Mode, the WebView2 runtime and Flutter 3.50.2
for Windows, and the final Windows debug build and manual EPUB checks passed on
the Windows host while Android manual checks passed on a fresh API 36 emulator.
Reading, tracking, statistics and Settings need no server and make no network
requests in this stage. The stage 500 Windows debug build and desktop smoke
checks passed on the Windows host with Flutter 3.50.2, Visual Studio Build
Tools 2022, Developer Mode, NuGet CLI and the WebView2 runtime: the app
launched, migrated and kept the existing library, showed the empty Statistics
state and saved and cleared the optional server address in Settings. Sync and
the server stages remain for later work; the optional server address is
stored only and is not contacted or tested yet.

## Shared reader shell and EPUB reader

The reader route `/reader/:bookId` opens both PDF and EPUB books outside the
application shell. An EPUB opens from Book details via Read or Continue
reading, or from the Reading section's Continue action; opening records the
last-opened time and moves a `to_read` or `paused` book to `reading`. A
format-aware controller factory returns a `PdfReaderDocumentController` or an
`EpubDocumentController`, and a format-aware surface builder returns the PDF
surface or `EpubReaderSurface`. The shared reader shell owns loading the book
record and file, the top bar, panels, lifecycle, progress loading and saving,
route back handling and the selection hint area. The reader column stays
mounted when a wide side panel opens or closes so the EPUB WebView does not
reload.

- PDF books keep page navigation, the page label and jump dialog, zoom and fit
  modes, and the PDF surface.
- EPUB books use the loopback WebView surface and an EPUB controls bar with
  previous/next page, the current chapter label from the TOC (falling back to
  the book title or `EPUB`) and a progress slider that calls `goToFraction`.
  The engine paginates reflowable content section by section; there is no
  fixed page count, page jump dialog, zoom or fit control. The Contents panel
  shows the nested EPUB TOC and jumps to chapter destinations. The Style action
  and Style panel appear for EPUB only and change font size, line height,
  margins and the Night, Light and Sepia theme immediately while persisting
  every change locally.
- Both formats share the Contents, Search, Bookmarks and Highlights panels.
  Location labels use `Page N` for PDFs and `Chapter N` (one-based section
  index) for EPUBs; an explicit bookmark label always wins.
- EPUB search runs inside the engine across the whole book, reports progress
  and result batches with CFIs and excerpts, draws temporary search highlights
  via the engine and jumps between matches with next/previous wrapping. EPUB
  has no page numbers in the search panel; it shows a searching progress state
  or `Searching…` instead. Sections without extractable text are reported as
  partial text when matches exist elsewhere and unavailable text when none do.
  Clearing the field or closing the panel clears the search highlights.
- EPUB bookmarks store a collapsed CFI locator with the section index and no
  CFI range, show `Chapter N` when no explicit label is set, and restore their
  CFI on jump. Editing a label keeps the locator and creation time; deletion
  asks for confirmation and tombstone-deletes the row. Invalid or old CFIs
  remain in the list and a jump falls back to the start of the book without
  crashing. PDF search and bookmarks keep their existing behavior.
- Book details shows Read or Continue reading for both formats and opens
  `/reader/<book id>`. The Reading section shows the last opened PDF or EPUB
  with its cover, progress bar, percentage and Continue action; PDFs also show
  their page line while EPUBs show `EPUB` and no page count.
- `ReaderProgressController` accepts either `PdfLocator` or `EpubLocator`,
  ignores a saved locator of the other format, clamps PDF pages and EPUB
  percentages only, and preserves EPUB CFI, chapter index and scroll offset.
  EPUB progress is restored from its CFI after the engine is ready, saved after
  the same debounce/commit/lifecycle/back/dispose rules as PDF progress, and
  remains local (not synced) in this stage.

## Reading time tracking

The reader measures active reading time locally for one open book. A reading
session is one continuous active segment with UTC start and end timestamps and
a whole-second duration.

- Tracking starts after saved progress has loaded and the reader view is shown.
  Missing books, missing files, loading errors and the loading state never start
  a tracker.
- Activity is any pointer down, pointer move, scroll wheel/pointer signal,
  keyboard key-down event, document position change or selection change inside
  the reader. While active, activity restarts the idle timer.
- The default idle timeout is two minutes. It is exposed as
  `ReadingSessionTracker.defaultIdleTimeout`, injectable through the tracker
  constructor for tests, and is not a user setting. When it expires, the active
  segment is finalized at that moment and counting stops; the gap is excluded
  until new activity starts a new segment.
- App lifecycle states `inactive`, `hidden`, `paused` and `detached` finalize
  the active segment immediately and cancel the idle timer. `resumed` starts a
  new segment only while the reader is still open and tracking was not already
  idle-paused. Idle-paused tracking stays idle across background and resume
  until activity arrives.
- Back and disposal finalize the active segment and await pending saves.
  Stopping and disposing are idempotent; late activity or lifecycle events are
  ignored and no callbacks or timers run after disposal.
- Sessions are written once through `ReadingSessionRepository.recordSegment`
  and pending segments are queued in order. A failed write reports through an
  optional `onSaveError` callback without interrupting reading, stays pending
  and retries on a later transition or stop. Successful writes are removed from
  the queue so stop and dispose never create duplicate rows. Non-positive
  segments (including a clock moving backwards) are dropped quietly; short
  positive segments are passed to the repository, which floors to whole seconds
  and writes no row under one second.
- The reader layer provides an injectable `readingSessionTrackerFactoryProvider`
  so tests use fake clocks, timer schedulers and repositories instead of real
  wall time. Reading sessions are local-only in this stage and are not synced
  or uploaded yet.

## Reader page turning

- Android volume keys turn pages: volume up moves to the next page and volume
  down moves to the previous page. `MainActivity` forwards volume keys through
  the `wise/reader_keys` channel only while a reader is active, so system
  volume still works elsewhere.
- On Windows and other desktop keyboards, Right/Down (and PageDown) move
  forward while Left/Up (and PageUp) move backward. Arrow and volume shortcuts
  are ignored while a text field or dialog has focus.
- On Android, tapping the right 32% of the reading surface turns to the next
  page and tapping the left 32% turns back; taps in the center, drags, active
  text selections and reader chrome are untouched. Both PDF and EPUB readers
  use the same page-turn path as the visible navigation controls.

## Reader Zen mode and visual polish

- The reader top bar includes a `Zen` toggle (`reader-action-zen`). Zen mode
  hides the top bar and bottom controls so the book fills the viewport; a
  floating restore control (`reader-zen-exit`) remains available on touch and
  compact layouts. Keyboard `Z` toggles Zen when no text input is focused and
  `Esc` exits Zen before any back action. Session tracking and progress saving
  continue normally in Zen mode.
- The EPUB Style panel uses miniature Night/Light/Sepia theme preview cards
  with sample line bars and inverted selected labels instead of tiny color
  swatches. Highlights panels use a 3 px vertical colored accent bar beside
  each quote.

## Local statistics

Statistics are computed on demand from `reading_sessions` joined with `books`;
there are no stored totals tables and no materialization step. The query works
entirely offline and updates reactively when sessions are recorded or book
titles change.

- Sessions are attributed to the local calendar date of their UTC `started_at`
  converted to device local time. A segment recorded at local midnight belongs
  to the new day, and midnight splitting in the session repository keeps stored
  rows from crossing local days.
- The 7, 30 and 90 day ranges are inclusive and end on today. Daily entries
  cover every calendar day in the range in order, with zero duration and zero
  sessions for days without reading. Day arithmetic uses local calendar date
  construction rather than fixed durations.
- Range totals, session counts, average session, best day, daily entries and
  per-book totals only include active positive sessions whose attributed day is
  inside the range. Zero, negative and tombstoned session rows are ignored.
- Average session duration is total seconds divided by session count rounded to
  the nearest whole second, or zero with no sessions. Best day is the day with
  the largest positive duration in range; ties choose the earlier day, and it
  is null when the range has no reading.
- Per-book totals sum range sessions, count sessions and set `lastReadAt` to the
  latest session `endedAt` in the range (UTC). Entries are ordered by duration
  descending, then lower-cased title ascending, then book identifier ascending.
  Removed books keep their session history in totals under the stored title.
- Current and longest streaks use all active positive sessions across recorded
  history, independent of the selected range. A reading day is a local calendar
  day with positive total duration. Longest streak is the longest run of
  consecutive reading days. Current streak counts consecutive reading days
  ending today when today has reading; if today has none but yesterday does, it
  counts the run ending yesterday, otherwise it is zero.
- `hasReadingHistory` distinguishes a completely empty session history from a
  selected range with no reading. Statistics need no server or network.

## Statistics screen

The Statistics section is a local dashboard backed by `statisticsProvider` and
computed on demand from real SQLite sessions; no illustrative numbers or
network calls are used.

- The hero strip uses display-scale total reading time with smaller muted `h`
  and `m` units, the selected range label, and a previous-period delta line
  computed from the preceding range (omitted when both periods are empty).
- The Current streak block shows the real day count, a 14-day square strip
  (`streak-days`) with hollow zero days, solid reading days and a framed today,
  and compact Sessions, Avg. session, Best day and Longest streak metrics.
- The Reading journey band shows `JourneySlopeChart`, a restrained monochrome
  climb line from the selected range's daily totals. Active days climb
  proportionally, zero days slip gently while staying bounded above the
  baseline, the latest point carries a boulder dot and a full summary is
  exposed to accessibility.
- `Daily reading` keeps the `stats-bar-<YYYY-MM-DD>` bar keys and semantics
  labels, adds subtle horizontal guide lines, and puts the joined `7d / 30d /
  90d` segmented control below the chart. The default range is 30 days.
- `Reading days` shows a 7-row by 16-column (112-day) monochrome heatmap of
  real daily intensity from 0 through 4 with a Less/More legend. A quiet
  `All time` note covers streaks without repeating sentences.
- `Recent sessions` lists the latest real active sessions with short local
  date, Literata book title and duration (no fabricated pages column).
- `Time of day` splits selected-range reading into Morning 06–12, Afternoon
  12–18, Evening 18–23 and Night 23–06 from each session's local start hour,
  with real duration shares and thin bars.
- `Per book` uses compact tabular rows: stored title and session count left,
  thin proportional bar middle, formatted time right. Removed books keep their
  history under the stored title.
- Empty history shows the stencil-mark empty state `No reading time yet.` with
  `Open a book to start counting.` and no fabricated numbers. A selected range
  without reading keeps the dashboard, zero values, range selector and clear
  in-card messages. Loading shows `stats-loading`; errors show `stats-error`
  with a Retry that refreshes the selected range.
- All screens remain overflow-free at 360, 800 and 1400 logical pixels.

## Settings and optional server address

The Settings section is local-first, with a balanced two-column grid at 720
logical pixels and wider and a single column on compact screens. It contains
only real local features; sync status, ping, devices and `Sync now` remain
deferred to stage 800.

- **Reading**: Night/Light/Sepia preview cards shared with the reader Style
  panel and `S / M / L / XL` type-size shortcuts (16/19/22/25 px) wired directly
  to `ReaderPreferencesRepository`.
- **Storage**: live active book count and total local book-file bytes from
  SQLite (`N books · X MB`), with no fake export or cache controls.
- **Optional server**: local-first status `Local only` / `Server address
  saved`, generalized copy with no Render hardcoding, URL field with
  `https://your-server.example.com` hint and `Save address` / `Use local only`
  actions. Accepted addresses are absolute `http`/`https` URLs with a host and
  no credentials, query or fragment; normalization trims whitespace, lowercases
  scheme and host, removes trailing slashes and preserves optional paths and
  explicit ports. Invalid input shows `settings-server-error`, writes nothing
  and keeps the previous value. `Server address saved.` and quiet clear
  confirmations follow successful writes. The address is stored locally only:
  no HTTP request, connection test, ping or sync uses it.
- **About**: Wise mark, name, boulder-`o` `One more page.` tagline, version
  `1.0.0` and a quiet slope rule.
- Stream loading/error states keep `settings-loading`, `settings-error` and
  Retry. Typing is preserved while unchanged stream data arrives. Touch targets
  are at least 48 logical pixels and 360/800/1400 layouts do not overflow.

## Known limits

- Reflowable EPUB 2 and 3 are the target. Fixed-layout, DRM-protected,
  media-overlay and TTS EPUBs are out of scope; EPUB content scripts are
  stripped and blocked, and remote resources are blocked. EPUB uses paginated
  flow only; `scroll_offset` is reserved in the locator for a later scroll
  mode.
- EPUB has no fixed page count or word count; the reader shows chapter labels
  and percentage progress. EPUB typography, margins and themes apply to book
  content only; the Flutter chrome stays monochrome. Reading preferences are
  local-only and are not synced yet.
- The EPUB engine is a pinned vendored `foliate-js` under
  `flutter_inappwebview`. Windows builds need NuGet CLI and the WebView2
  runtime; Android allows loopback cleartext only for `127.0.0.1` and
  `localhost`. The engine decision is in
  [`docs/epub_engine_decision.md`](docs/epub_engine_decision.md).
- PDF metadata depends on the file's information dictionary. A missing title
  falls back to the file name; a missing author leaves the author list empty.
- Encrypted or password-protected PDFs are reported as failed imports. DRM or
  encrypted EPUBs are reported the same way.
- PDF search, selection and highlights need a text layer; scanned PDFs have
  none. OCR is out of scope.
- Windows builds require a Windows host with Visual Studio. pdfrx also requires
  Windows Developer Mode for its native build. EPUB verification on Windows
  additionally needs the NuGet CLI on `PATH` and the WebView2 runtime.
- The Linux host needs Clang to build the pdfrx PDFium assets.
- EPUB highlights, notes, progress, bookmarks and reading preferences are
  local-only and are not synced yet. A highlight must fit in one rendered
  section; cross-section highlights are out of scope.
- Reading time is measured locally while a book is open in the foreground. The
  two minute idle timeout is fixed and is not a user setting.
- Sessions are append-only and local-only in this stage; there is no manual
  session editing, deletion, export or upload yet.
- Statistics are computed locally from stored sessions and use local calendar
  days; server-computed statistics arrive in later stages.
- Removing a book preserves its historical reading time under the stored book
  title.
- The optional server address is stored locally for future sync and is not
  contacted, tested or used for synchronization in this stage; no server is
  required for the client.
- Existing limits for PDF OCR, EPUB formats and engine requirements still
  apply.
- No `01`–`04` numeric title indices are used anywhere; all descriptions stay
  terse. Statistics heatmap, journey chart, recent sessions and time-of-day
  panels derive from real local SQLite rows only.
- Sync status, server ping, device lists and `Sync now` remain out of scope for
  stage 550 and belong to stage 800; no fake sync UI is shown.
- Manual Android checks need a physical device or a fresh emulator; the
  `wise_api36` emulator was unstable during the library work and may need a
  fresh data wipe before manual checks. Windows builds cannot be produced on
  the Linux development host; they require a Windows host with Visual Studio,
  Developer Mode, NuGet CLI and the WebView2 runtime. The Windows project is
  present, and the stage 500 Windows debug build passed on the Windows host.

## Tests and generated code

```sh
cd client
flutter pub get
dart run build_runner build
flutter analyze
flutter test
flutter build apk --debug
```

Tests use an in-memory Drift database, a temporary storage root and fake
pickers, so they never open the native file picker. Reader widget tests use a
fake document controller and a fake surface, so they never open the native PDF
viewer or WebView. The EPUB locator tests cover the CFI JSON contract and the
spike server tests cover loopback serving, tokens, traversal rejection, MIME
types and disposal. The PDF and EPUB fixtures in `test/fixtures/` are
generated for the project; their README records what each one contains and how
to regenerate them (`generate_reader_pdf.py` and
`generate_epub_reader_fixtures.py`). Host tests render the first page of the
sample PDF with pdfrx and open the reader PDF fixture to check pages, rotation,
outline, text extraction and the empty text layer of the image-only fixture.
The EPUB engine host, bridge parsing and document controller have dedicated
unit tests; the engine gate was verified manually on Android and Windows.

## Layout

```text
client/
  lib/
    main.dart
    app/
      app.dart              Root widget and MaterialApp.router
      router.dart           go_router configuration
      shell.dart            Rail and bottom navigation shell
    design/
      tokens.dart           Colours, spacing, radii, borders and typography
      theme.dart            Dark chrome theme and light reading theme
    core/
      database/
        app_database.dart   Drift schema, tables and migrations
        app_database.g.dart Generated Drift code
        database_providers.dart  Database provider
    features/
      library/domain/       Library value types
      library/data/         Repository and import pipeline
      library/presentation/library_screen.dart
      reading/domain/       Locators, documents, search, annotations and reading sessions
      reading/data/         Reader and session repositories, pdfrx/EPUB controllers, engine host and bridge
      reading/application/  Progress controller, reading session tracker and draft builders
      reading/presentation/ Reader shell, panels, preview cards, Zen mode and Reading section
      stats/domain/         CalendarDay, ranges, daily, book, heatmap, recent and time-of-day types
      stats/data/           On-demand local statistics aggregation repository
      stats/presentation/   Statistics screen, bar chart, journey chart and formatting helpers
      settings/domain/      Server address normalization and AppSettings value type
      settings/data/        Local app settings repository
      settings/presentation/Settings screen with Reading, Storage, Server and About panels
      design/               Tokens, theme, brand marks and Sisyphus motifs
    shared/
      widgets/
        section_scaffold.dart
        empty_state.dart
  assets/fonts/             Bundled IBM Plex Mono and Literata TTF files
  assets/epub_reader/       Bridge page, bridge scripts/styles and vendored foliate-js
  docs/epub_engine_decision.md  EPUB engine decision, spike results and approval
  test/                     Unit and widget tests, fixtures and helpers
  android/                  Android project
  windows/                  Windows project
```

The API contract shared with the server is in `../contracts/`.
