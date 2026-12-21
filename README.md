<p align="center">
  <img src="design/brand/icons/png/app-icon-256.png" alt="Wise app icon: Sisyphus pushing the boulder up the slope against the moon" width="140">
</p>

<h1 align="center">WISE</h1>

<p align="center"><strong>ONE MORE PAGE.</strong></p>

<p align="center">A local-first reading hub for Android and Windows.</p>

Wise brings PDF and EPUB books into one quiet, local-first library. It keeps your place, collects your bookmarks, highlights and notes, tracks the time you spend reading, and turns that time into simple, honest statistics. Books, progress, preferences and reading sessions live on your device first. No account, no feed, no interruptions.

## The Sisyphus idea

Wise is built around the image of Sisyphus pushing the boulder up the hill against the moon. The myth is not about reaching the summit. It is about the return: the small, repeated act of showing up again.

That image gives the app its structure and its name.

- **The moon** is the text, always there even when the page is difficult.
- **The slope** is the practice, the habit of returning.
- **The stone** is the book, with all its weight and attention.
- **The reader** is the small figure who keeps pushing.


<p align="center">
  <img src="design/brand/marks/mark-primary.svg" alt="The Wise primary mark, showing Sisyphus, the stone, the slope and the moon" width="150">
  <img src="design/brand/marks/mark-stencil-paper.svg" alt="The Wise one-colour stencil mark" width="150">
  <img src="design/brand/marks/mark-stencil-ink.svg" alt="The Wise ink stencil mark" width="150">
</p>

## Design system

Wise keeps the restrained, high-contrast language of a printed book and a monospaced notebook.

- **Chrome:** black, paper white and cool grey; one-pixel rules, sharp corners, no shadows, no gradients, no glass.
- **Reading surfaces:** Night, Light and Sepia apply only to the book content while the app chrome stays monochrome.
- **Colour:** the chrome is almost entirely black, white and grey. Yellow, green, blue and pink are reserved for highlights inside the reading surface.
- **Type:** **IBM Plex Mono** for controls, labels, numbers and metadata; **Literata** for book titles, covers and the reading surface.
- **Details:** fine slope rules, stencil marks in empty states and launch, deterministic monochrome fallback covers, theme preview cards, quiet motion and a distraction-free Zen mode.

| Token | Value | Use |
| --- | --- | --- |
| Ink | `#000000` | Chrome and page |
| Paper | `#FFFFFF` | Primary text and active controls |
| Stone | `#4B4B4B` | Artwork, secondary structure |
| Muted | `#8A8A8A` | Metadata and quiet labels |
| Line | `#262626` | Rules and borders on dark |
| Surface | `#0A0A0A` | Night reading surface |
| Sepia | `#F3E9D6` | Sepia reading surface |

| Reading theme | Background | Text | Muted | Line |
| --- | --- | --- | --- | --- |
| Night | `#0A0A0A` | `#E8E4D8` | `#8A8A8A` | `#262626` |
| Light | `#FFFFFF` | `#111111` | `#6F6F6F` | `#D8D8D8` |
| Sepia | `#F3E9D6` | `#2A2118` | `#7B6A54` | `#D8C7AA` |

| Highlight | Value |
| --- | --- |
| Yellow | `#F2C94C` |
| Green | `#6FCF97` |
| Blue | `#56CCF2` |
| Pink | `#F28DB2` |

The typefaces are bundled with the app as original TrueType releases under the SIL Open Font License. IBM Plex Mono and Literata are used consistently across Android and Windows.

## Features

### Library

A shelf that stays calm as it grows. Import PDF and EPUB files, keep their metadata and covers, and move between them without a feed or a store.

- Import PDF and EPUB books from the device.
- Metadata extraction for titles, authors, descriptions, page counts where available and covers.
- Generated monochrome fallback covers in multiple deterministic variants, so a shelf of coverless books still looks composed.
- Search by title, subtitle or author.
- Sort by recent, title or author.
- Filter by reading status: All, To read, Reading, Finished, Paused and Abandoned, with live counts.
- A Continue Reading card for the last opened book, with its cover, title, author, progress and a direct Resume action.
- Book details with progress strip, tag pills, status, rating, notes and highlights preview, and removal.

### Reading

Both formats open in one full-screen reader with a shared shell, panels and reading session tracking.

**PDF**

- Page navigation with previous and next, a page slider, a page label and a validated jump-to-page dialog.
- Zoom controls and three fit modes: Fit width, Fit page and Actual size.
- Nested table of contents when the PDF provides an outline.
- In-book text search with highlighted matches and next/previous movement.
- Saved position, including page, offset and zoom.
- Bookmarks with optional labels.
- Text selection, highlights in four colours and multiline notes.

**EPUB**

- Reflowable EPUB 2 and 3 books presented in paginated chapter mode.
- Chapter navigation through the table of contents and a progress slider.
- In-book search across the whole book, with match highlighting and next/previous movement.
- Saved position as a stable CFI locator, restored when the book is opened again.
- Bookmarks with optional labels.
- CFI-anchored highlights and notes that stay on the same text through typography, margin, theme and window changes.
- Font size, line height, margin and reading theme controls in the Style panel: Night, Light and Sepia preview cards.

**Shared reader**

- Tap zones on Android, arrow and page keys on Windows, and volume-key page turning on Android.
- A distraction-free Zen mode that hides the chrome while keeping progress and reading time recording.
- Page turns and navigation never wait for the network.
- Reading sessions start when a book is open, pause when the app is away or you are idle, and survive restarts without double counting.

### Reading time and statistics

Reading time is counted locally and honestly. A session begins when a book is open, pauses when the app leaves the foreground or the reader is idle, and records only active time. Sessions that cross midnight are split across local days.

The Statistics screen turns those sessions into a dashboard:

- Display-size total reading time with a previous-period comparison.
- Current and longest streaks with a 14-day square strip.
- Daily reading bars for 7, 30 and 90 day ranges, with previous-day guides.
- A quiet Sisyphus journey slope chart drawn from real daily time.
- A 16-week reading-days heatmap.
- Recent reading sessions with book titles and durations.
- Time-of-day breakdown: Morning, Afternoon, Evening and Night.
- Per-book totals with thin monochrome bars.

No illustrative numbers, fake sync states or server lookups. Every value comes from the books and sessions on the device.

### Local-first by default

Wise is designed to work without a server or an account.

- Book files, covers, progress, bookmarks, highlights, notes, reading preferences and reading sessions stay on the device.
- Library, PDF reading, EPUB reading, annotations, reading time and statistics all work offline.
- Storage is local SQLite, with versioned upgrades that preserve existing books and reading data.
- Settings includes Reading preferences, a live local Storage summary, About and an optional server address stored for future sync. Nothing in the current client requires that address or makes a network request while reading.

### Built for Android and Windows

One app, two layouts.

- **Android:** compact bottom navigation, touch-first controls, adaptive and monochrome launcher icons, dark Sisyphus launch screen, tap zones and volume-key page turns.
- **Windows:** wide sidebar rail with the Wise mark and tagline, keyboard navigation, full-window reader and a native Windows icon.
- Responsive layouts from 360 to 1400 logical pixels with no overflow.
- The chrome uses IBM Plex Mono and the reading surface uses Literata on both platforms.

## Screens

### Library

<p align="center">
  <img src="design/prototype/screens/desktop-library.png" alt="Wise Library on desktop, showing the sidebar rail, Continue Reading card and book shelf" width="640">
  <img src="design/prototype/screens/mobile-library.png" alt="Wise Library on mobile, showing the bottom navigation, Continue Reading card and book list" width="190">
</p>

### Book details

<p align="center">
  <img src="design/prototype/screens/desktop-detail.png" alt="Wise book details on desktop, with cover, tags, progress and highlights" width="640">
  <img src="design/prototype/screens/mobile-detail.png" alt="Wise book details on mobile" width="190">
</p>

### Import

<p align="center">
  <img src="design/prototype/screens/desktop-import.png" alt="Wise import screen on desktop" width="640">
  <img src="design/prototype/screens/mobile-import.png" alt="Wise import screen on mobile" width="190">
</p>

### Reader

<p align="center">
  <img src="design/prototype/screens/desktop-reader.png" alt="Wise reader on desktop in the Night theme" width="640">
  <img src="design/prototype/screens/mobile-reader.png" alt="Wise reader on mobile in the Night theme" width="190">
</p>

<p align="center"><em>Night reading surface with the quiet reader chrome and progress controls.</em></p>

<p align="center">
  <img src="design/prototype/screens/desktop-reader-notes.png" alt="Wise reader on desktop with highlights and notes panel open" width="640">
  <img src="design/prototype/screens/mobile-reader-notes.png" alt="Wise reader on mobile with highlights and notes panel open" width="190">
</p>

<p align="center"><em>Highlights, notes and the reading panel.</em></p>

<p align="center">
  <img src="design/prototype/screens/desktop-reader-sepia.png" alt="Wise reader on desktop in the Sepia theme" width="640">
  <img src="design/prototype/screens/mobile-reader-sepia.png" alt="Wise reader on mobile in the Sepia theme" width="190">
</p>

<p align="center"><em>Sepia reading surface with Literata typography.</em></p>

### Statistics

<p align="center">
  <img src="design/prototype/screens/desktop-stats.png" alt="Wise Statistics dashboard on desktop" width="640">
  <img src="design/prototype/screens/mobile-stats.png" alt="Wise Statistics dashboard on mobile" width="190">
</p>

### Settings

<p align="center">
  <img src="design/prototype/screens/desktop-settings.png" alt="Wise Settings on desktop" width="640">
  <img src="design/prototype/screens/mobile-settings.png" alt="Wise Settings on mobile" width="190">
</p>

## Artwork and brand

The full brand family lives in [`design/brand/`](design/brand/): marks, elements, lockups, application icons, launcher layers, splash screens, social card, poster and slope pattern. The original artwork and early colour studies are in [`assets/`](assets/).

### Original Sisyphus artwork

<p align="center">
  <img src="assets/wise_logo_sisifus.svg" alt="Original Sisyphus artwork: a figure pushing a boulder up a slope toward the moon" width="560">
</p>

<p align="center">
  <a href="assets/wise_logo_sisifus.svg">Vector artwork</a> · <a href="assets/wise_logo.jpg">Monochrome original</a> · <a href="assets/wise_logo_color.jpg">Colour original</a> · <a href="design/brand/source/original-sisyphus.svg">Original brand source</a>
</p>

### Application icons and marks

<p align="center">
  <img src="design/brand/icons/png/app-icon-256.png" alt="Wise application icon" width="110">
  <img src="design/brand/icons/png/adaptive-preview-432.png" alt="Android adaptive icon preview" width="110">
  <img src="design/brand/icons/png/monochrome-108.png" alt="Android monochrome themed icon" width="110">
  <img src="design/brand/marks/mark-primary.svg" alt="Wise primary mark" width="110">
</p>

<p align="center">
  <a href="design/brand/icons/png/app-icon-1024.png">App icon 1024</a> · <a href="design/brand/icons/wise.ico">Windows icon</a> · <a href="design/brand/icons/app-icon-adaptive-bg.svg">Adaptive background</a> · <a href="design/brand/icons/app-icon-adaptive-fg.svg">Adaptive foreground</a> · <a href="design/brand/icons/app-icon-monochrome.svg">Monochrome icon</a> · <a href="design/brand/icons/notification-icon.svg">Notification icon</a>
</p>

### Elements, lockups and graphics

<p align="center">
  <img src="design/brand/elements/moon.svg" alt="Moon element" width="92">
  <img src="design/brand/elements/stone.svg" alt="Stone element" width="92">
  <img src="design/brand/elements/slope.svg" alt="Slope element" width="92">
  <img src="design/brand/elements/reader.svg" alt="Reader element" width="92">
</p>

<p align="center">
  <img src="design/brand/lockups/lockup-stacked-dark.svg" alt="Wise stacked lockup on dark" width="190">
  <img src="design/brand/graphics/splash-dark.svg" alt="Wise dark splash screen" width="120">
  <img src="design/brand/graphics/poster-one-more-page.svg" alt="One More Page poster" width="150">
  <img src="design/brand/graphics/social-card.svg" alt="Wise social card" width="240">
</p>

<p align="center">
  <img src="design/brand/graphics/pattern-slope.svg" alt="Wise slope pattern" width="420">
</p>

<p align="center">
  <a href="design/brand/lockups/">Lockups</a> · <a href="design/brand/elements/">Elements</a> · <a href="design/brand/graphics/">Graphics</a> · <a href="design/brand/icons/">Icons</a> · <a href="design/brand/marks/">Marks</a> · <a href="design/brand/source/">Source artwork</a> · <a href="design/tokens/tokens.json">Design tokens</a> · <a href="design/README.md">Design reference</a>
</p>

---

Wise is still in development. ( server support incoming )
