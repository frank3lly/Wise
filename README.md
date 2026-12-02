# Wise

Wise is a personal reading hub. It keeps a library of PDF and EPUB books, remembers where you stopped reading, stores your bookmarks, highlights and notes, and tracks how much time you spend reading. A small server keeps that data in sync between your Android phone and your Windows computer.

## Current state

No application code exists yet. The initial setup creates the two project skeletons:

- `client/`: Flutter application for Android and Windows.
- `server/`: Node.js, Fastify and Postgres sync server.

## What the app supports

- PDF and EPUB only.
- A local library with metadata, covers, search, sort and reading status.
- A reader with progress, table of contents, bookmarks, highlights and notes.
- Reading time tracking and simple statistics.
- Offline-first operation. The server is a sync target, not a requirement for reading.
- Book files stay on the device. The server stores metadata, progress and annotations only.

## Design reference

The old app used a high-contrast monochrome interface: black background, white text, thin borders and monospace accents. Wise keeps that language. The reading surface adds light and sepia themes and muted highlight colors, but the application chrome stays minimal and monochrome.

## Repository layout

- `client/`: Flutter client.
- `server/`: Node.js server.
- `contracts/`: domain model and OpenAPI contract shared by both projects.
- `README.md`, `.gitignore`, `.editorconfig`: repository documentation and hygiene.

## Development prerequisites

- Flutter stable with Android tooling for the client.
- A Windows machine with Visual Studio for Windows release builds.
- Node.js 22 or newer for the server.
- A Postgres database. Local development can use Docker; production uses Neon.
