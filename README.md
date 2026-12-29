<p align="center">
  <img src="design/brand/icons/png/app-icon-256.png" alt="Wise app icon: Sisyphus pushing the boulder up the slope against the moon" width="120">
</p>

<h1 align="center">WISE</h1>

<p align="center"><strong>ONE MORE PAGE.</strong></p>

<p align="center">A local-first reading hub for Android and Windows.</p>

Wise brings PDF and EPUB books into one quiet, local-first library. It keeps your place, saves bookmarks, highlights and notes, tracks reading time and turns it into simple statistics. Everything stays on your device ( personal server support comming later ) — no account, no feed, no ads, no interruptions.

## Install

### Windows

1. Download **`Wise-Setup.exe`** from the [latest release](https://github.com/frank3lly/Wise/releases/latest).
2. Run the installer. It installs Wise for your Windows user and creates Start Menu and desktop shortcuts.
3. Launch Wise from the shortcut.

Requires Windows 10/11 x64 and the WebView2 runtime (preinstalled on most Windows systems).

### Android

1. Download **`Wise.apk`** from the [latest release](https://github.com/frank3lly/Wise/releases/latest).
2. Open the APK on your phone and allow installation from unknown sources if prompted.
3. Launch Wise from your app drawer.

Developer build instructions are in [`client/README.md`](client/README.md).

## How to use Wise

- **Import books:** Open **Library** and tap **Import** to add PDF or EPUB files. On Android, you can also share a book or choose **Open with → Wise**.
- **Read:** Open a book from the library. Use tap zones or volume keys on Android, or the arrow keys on Windows. Reader panels hold contents, search, bookmarks, highlights and style settings.
- **Highlight and annotate:** Select text to copy it, look up a word, translate it, highlight it in one of four colours, or add a note. Saved highlights appear in the book's details.
- **Track progress:** Wise saves your place automatically. **Statistics** shows reading time, streaks, daily reading, a heatmap, recent sessions and per-book totals.
- **Make it yours:** Choose Night, Light or Sepia in the reading style panel, adjust type size, and use Zen mode to hide the reader chrome. Reading preferences and storage information live in **Settings**.

## Screenshots

### Windows

<p align="center">
  <img src="screenshots/windows-library.png" width="49%" alt="Wise Library on Windows">
  <img src="screenshots/windows-stats.png" width="49%" alt="Wise Statistics on Windows">
</p>

### Android

<p align="center">
  <img src="screenshots/android-library.jpg" width="24%" alt="Wise Library on Android">
  <img src="screenshots/android-reader.jpg" width="24%" alt="Wise reader on Android">
  <img src="screenshots/android-details.jpg" width="24%" alt="Wise book details on Android">
</p>
<p align="center">
  <img src="screenshots/android-highlights.jpg" width="24%" alt="Wise highlights on Android">
  <img src="screenshots/android-stats.jpg" width="24%" alt="Wise Statistics on Android">
  <img src="screenshots/android-settings.jpg" width="24%" alt="Wise Settings on Android">
</p>

## Design

Wise uses a quiet monochrome chrome — black, paper white and cool grey — with 1 px rules, sharp corners and no gradients or shadows. **IBM Plex Mono** is used for the interface and **Literata** for book titles and reading text. The reading surface supports Night, Light and Sepia themes; highlights use yellow, green, blue and pink. The app is shaped by the Sisyphus boulder, slope and moon.

## Brand and assets

<p align="center">
  <img src="design/brand/icons/png/app-icon-256.png" alt="Wise application icon" width="88">
  <img src="design/brand/icons/png/adaptive-preview-432.png" alt="Android adaptive icon preview" width="88">
  <img src="design/brand/icons/png/monochrome-108.png" alt="Android monochrome themed icon" width="88">
  <img src="design/brand/marks/mark-primary.svg" alt="Wise primary mark" width="88">
</p>

The full brand family lives in [`design/brand/`](design/brand/) (marks, icons, lockups, elements, splashes and graphics). Original artwork and colour studies are in [`assets/`](assets/). See also the [design guide](design/README.md) and [design tokens](design/tokens/tokens.json).

---

Wise is still in development :). (Server support incoming.)
