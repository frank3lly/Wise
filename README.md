# Wise

Wise is a personal reading hub. It keeps a library of PDF and EPUB books, remembers where you stopped reading, stores your bookmarks, highlights and notes, and tracks how much time you spend reading. A small server keeps that data in sync between your Android phone and your Windows computer.

## Current state

The foundation, local library, PDF reader, EPUB reader, local reading time and statistics, local-first Settings and the human design alignment pass are in place. The repository has the design reference and artwork, the shared domain model and version 1 API contract, a Fastify server skeleton with health and keepalive routes, and a Flutter application built on the monochrome design system with the Sisyphus brand icons, adaptive Android icon, dark splash, in-app marks and quiet slope/boulder details. The Flutter app imports PDF and EPUB files, keeps them on the device, stores metadata, covers and generated monochrome fallback covers, provides search, sort, filters, Continue Reading hero card, book details with progress strip and live highlights preview, ratings and removal, and reads both formats. PDFs have page navigation, zoom and fit modes, contents, in-book search, saved progress, continue reading, bookmarks, and highlights with notes. Reflowable EPUB 2/3 books have paginated chapter reading, a table of contents, local typography, margins and Night/Light/Sepia preview-card themes, CFI progress and continue reading, in-book search, bookmarks, and CFI-anchored highlights with notes, using a pinned local `foliate-js` engine in a WebView. The reader records active reading sessions locally with idle and lifecycle handling, midnight splitting and duration flooring, supports a distraction-free Zen mode, and the Statistics dashboard shows total time with display-scale hero typography, previous-period delta, 14-day streak strip, journey slope chart, daily bars, 16-week heatmap, recent sessions, time-of-day breakdown and per-book totals for 7, 30 and 90 day ranges. Settings uses a local-first two-column layout with Reading preferences, live Storage summary, an optional generalized server address stored on the device for future sync, and About. The app works locally without a server: the optional address is configured only and no sync or server is required for any current client feature. Later stages add server persistence, sync and the sync engine.

- `client/`: Flutter application for Android and Windows.
- `server/`: Node.js, Fastify and Postgres sync server.

## What the app supports

- PDF and EPUB only.
- A local library with metadata, covers, search, sort and reading status.
- A reader with progress, table of contents, bookmarks, highlights and notes.
- Local reading time tracking with daily totals, streaks and per-book statistics.
- A local-first Settings screen with Reading preferences, live storage summary, About and an optional stored server address for future sync.
- Offline-first operation. The server is a sync target, not a requirement for reading.
- Book files stay on the device. The server stores metadata, progress and annotations only.

## Design reference

The old app used a high-contrast monochrome interface: black background, white text, thin borders and monospace accents. Wise keeps that language. The reading surface adds light and sepia themes and muted highlight colors, but the application chrome stays minimal and monochrome.

The complete design reference — the Sisyphus mark and asset family, colour and type tokens, and a clickable Android/Windows client prototype — lives in `design/`. Open `design/index.html` through a local server to review it:

```sh
python3 -m http.server 8080
# http://localhost:8080/design/
```

## Repository layout

- `client/`: Flutter client.
- `server/`: Node.js server.
- `contracts/`: domain model and OpenAPI contract shared by both projects.
- `design/`: mark, design tokens and the client design reference.
- `assets/`: original logo and artwork source files used by the design reference.
- `README.md`, `.gitignore`, `.editorconfig`: repository documentation and hygiene.

## Development prerequisites

- Flutter stable with Android tooling for the client.
- A Windows machine with Visual Studio for Windows release builds.
- Node.js 22 or newer for the server.
- A Postgres database. Local development can use Docker; production uses Neon.
