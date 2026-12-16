# EPUB engine decision

## Status

**The preferred engine is not approved yet. The stage 400 gate is blocked on
Windows verification.**

Android spike checks passed on a fresh Android 36 emulator. The Windows host
available to this development session does not meet the spike requirements, so
`flutter build windows --debug` and the Windows spike checks were not run. The
gate in sub-spec 401 requires both Android and Windows verification;
accordingly stage 400 stops at 401, and sub-specs 402 through 408 have not been
started. The remaining stage 400 specs must stay paused until a Windows host
can run the spike, or the specs must be revised with the owner if Windows
verification fails or the Windows environment cannot be provided.

## Candidates considered

- **Preferred: `flutter_inappwebview` 6.1.5 with a pinned vendored
  `foliate-js`.** It provides reflowable pagination, CFI parsing and
  resolution, nested navigation documents, search with match CFIs, selective
  SVG annotation overlays, injected typography styles and reading themes on
  both Android and Windows through one bridge page. The WebView host uses a
  local loopback HTTP server and a restrictive content security policy.
- **Readium Flutter/native toolkits.** Not selected because the Readium
  plugins do not support Windows. The product targets Android and Windows.
- **`open_epub`.** Not selected because the package is discontinued and is not
  declared for Windows.
- **Fallback: a pure Dart renderer using `epub_core`.** `epub_core` is already
  the stage 200 metadata parser, not a reader engine. A Dart renderer remains
  the fallback if the WebView path cannot be made reliable on Windows, but it
  would require revising the remaining stage 400 specs before implementation.

## Pinned engine assets

The engine is vendored under `client/assets/epub_reader/vendor/foliate/` from
`johnfactotum/foliate-js` commit
`78914aef4466eb960965702401634c2cb348e9b1`. No branch or moving reference is
used, and no CDN or network fetch loads engine assets at runtime.

Vendored modules:

- `view.js`
- `epub.js`
- `epubcfi.js`
- `paginator.js`
- `progress.js`
- `overlayer.js`
- `search.js`
- `text-walker.js`
- `fixed-layout.js`
- `vendor/zip.js`

`reader.js` and the demo UI are not vendored; the app owns its bridge page in
`client/assets/epub_reader/`.

Licence files kept next to the engine files:

- `client/assets/epub_reader/vendor/foliate/LICENSE`: foliate-js MIT licence.
- `client/assets/epub_reader/vendor/foliate/LICENSE-zip.js`: zip.js BSD
  3-Clause licence (Gildas Lormeau, bundled as `vendor/zip.js`).

The bundled Literata TTF files are served from `client/assets/fonts/` through
the loopback host during typography checks. They are not duplicated under the
engine assets.

## Loading strategy and security boundary

- `EpubSpikeServer` binds an `HttpServer` to `127.0.0.1` on a random port
  (`port 0`).
- Each server instance generates a fresh 256-bit cryptographically random
  URL-safe token. The bridge page is at `/reader/<token>`; the one open book
  is at `/book/<token>`. A wrong token or unknown path returns 404. Tokens are
  never reused across books or server restarts and are never logged.
- Only an exact allowlist of bundled assets is served under
  `/assets/epub_reader/` and `/assets/fonts/`. Path traversal attempts,
  duplicate slashes, backslash/encoded traversal and NUL bytes are rejected
  with 403; non-GET/HEAD methods return 405.
- Responses use correct MIME types and `Cache-Control: no-store`,
  `X-Content-Type-Options: nosniff` and `Referrer-Policy: no-referrer`.
- The HTML bridge page sends the restrictive policy:

  ```text
  default-src 'none'; script-src 'self';
  style-src 'self' 'unsafe-inline' blob:;
  img-src 'self' data: blob:; font-src 'self' data: blob:;
  connect-src 'self'; frame-src 'self' blob:; media-src 'none';
  object-src 'none'; worker-src 'none'; base-uri 'none';
  form-action 'none'; frame-ancestors 'none'
  ```

- Android allows cleartext only for loopback through
  `client/android/app/src/main/res/xml/network_security_config.xml`:
  `base-config` has `cleartextTrafficPermitted="false"` and only a
  `domain-config` for `127.0.0.1` and `localhost` permits cleartext. No global
  `usesCleartextTraffic="true"` is set. The `INTERNET` permission is declared
  for the loopback socket.
- The WebView loads the loopback page with JavaScript enabled so the bridge and
  engine can run. File and content access are disabled, file/content URL
  access is disabled, browser zoom and built-in zoom controls are disabled,
  WebView scrolling is disabled, cache is disabled, and multiple windows are
  disabled. File access from file URLs and universal access from file URLs are
  false.
- `shouldOverrideUrlLoading` allows only the loopback origin, same-origin blob
  URLs and `about:blank`; external navigation is cancelled and counted in the
  spike diagnostics.
- `shouldInterceptRequest` allows the loopback origin, `data:`/`about:` and
  same-origin blobs; any other resource request receives an empty 403 response.
- Book scripts are blocked in three layers: the section loader rejects script
  manifest items, the bridge parses and strips `<script>`, embedded frames and
  `on*` / `javascript:` attributes from section HTML, and every sanitized
  section receives a meta content security policy with `script-src 'none'`,
  `connect-src 'none'` and no remote image/font sources.
- External links in book content are prevented in the bridge and reported as a
  blocked navigation; book content never opens a browser window.
- The loopback server cancels its subscription and closes the listener with
  `force: true` when the host screen is disposed or opening fails.

### Engine assets and bridge page

- `client/assets/epub_reader/index.html` is the bridge page and carries the
  content security policy meta tag.
- `client/assets/epub_reader/bridge.js` is the ES module that imports the
  vendored `foliate-js` engine and owns the command/event protocol.
- `client/assets/epub_reader/bridge.css` sets the full-viewport, unscrollable
  bridge and engine container.

### Bridge protocol

Payloads are JSON. Dart sends commands by evaluating
`window.wiseEpubBridge.receive(<json string>)`; the JS bridge serializes
commands through an internal queue and emits events with
`window.flutter_inappwebview.callHandler('wiseEpubBridge', <json string>)`.

Commands:

- `{"type":"ping"}`: reports page readiness again.
- `{"type":"open","bookUrl":"http://127.0.0.1:<port>/book/<token>"}`: opens the
  single loopback book. The URL must use the page origin and `/book/` path.
- `{"type":"getToc"}`: emits the current table of contents.
- `{"type":"goTo","target":"<CFI or href>"}`: navigates to a CFI or chapter
  href.
- `{"type":"goToSearchResult","cfi":"<CFI>"}`: navigates to a search match CFI.
- `{"type":"next"}` / `{"type":"previous"}`: turns one page.
- `{"type":"goToFraction","fraction":0.0}`: navigates to a 0–1 overall
  fraction.
- `{"type":"deselect"}`: clears the engine selection.
- `{"type":"addDebugHighlight","id":"<id>","cfiRange":"epubcfi(...)","color":"#RRGGBB","note":"optional"}`:
  adds an overlay highlight for the CFI range.
- `{"type":"removeDebugHighlight","id":"<id>"}`: removes that overlay.
- `{"type":"search","query":"<text>"}`: starts a case-insensitive whole-book
  search, cancelling any previous search.
- `{"type":"clearSearch"}`: removes search highlights and clears search state
  without affecting user annotations.
- `{"type":"style","fontSize":19,"lineHeight":1.85,"margin":"standard","fontFamily":"Literata","theme":{"name":"night","background":"#0A0A0A","text":"#E8E4D8","muted":"#8A8A8A","line":"#262626","link":"#8A8A8A"}}`:
  applies typography, margin and theme CSS to book content and re-applies the
  current CFI after reflow. `setStyle` is accepted as an alias.
- `{"type":"close"}`: closes the engine view and reports `closed`.

Events:

- `{"type":"pageReady","protocol":1}`: bridge module loaded and ready for
  commands.
- `{"type":"ready","metadata":{"title":"","author":"","language":"","sectionCount":5},"toc":[{"label":"","href":"","children":[]}]}`:
  book opened; metadata and nested TOC available. This is emitted before the
  initial relocation so a queued restore can run afterwards.
- `{"type":"relocated","cfi":"epubcfi(...)","fraction":0.0,"sectionIndex":0,"chapterLabel":"..."}`:
  collapsed CFI at the start of the visible text, overall engine fraction
  clamped to 0–1, zero-based spine section index and current TOC label.
- `{"type":"selection","text":"","cfi":"epubcfi(...)","cfiRange":"epubcfi(...)","sectionIndex":0}`:
  current selection; empty selection has empty text and null CFI fields.
- `{"type":"searchStarted","query":"..."}`
- `{"type":"searchProgress","query":"...","progress":0.0}`
- `{"type":"searchResults","query":"...","results":[{"cfi":"epubcfi(...)","excerpt":"...","sectionIndex":0}],"total":1}`
- `{"type":"searchComplete","query":"...","total":1}`
- `{"type":"searchCleared"}`
- `{"type":"toc","toc":[...]}`
- `{"type":"annotationTap","id":"...","cfiRange":"epubcfi(...)","color":"#RRGGBB","sectionIndex":0}`
- `{"type":"blockedNavigation","url":"https://..."}`
- `{"type":"error","command":"goTo","message":"..."}`
- `{"type":"closed","reason":"command"}`

The scripted fixture attempts to emit a `scriptExecuted` event if its script
runs. It is not part of the engine protocol; the spike host treats it as a
failure alarm, and a successful run has zero such events.

## Typography and theme values

The spike applies typography and themes to book content only; the Flutter
chrome stays monochrome.

| Margin | Inline padding | Paginator max-inline-size | Paginator gap |
| --- | --- | --- | --- |
| narrow | 16 px | 760 px | 6% |
| standard | 32 px | 700 px | 7% |
| wide | 64 px | 640 px | 8% |

- Font size range for the spike style command: 14–28 px, default 19 px.
- Line height range: 1.3–2.2, default 1.85.
- Reading font: Literata regular and italic from
  `/assets/fonts/Literata-Regular.ttf` and
  `/assets/fonts/Literata-Italic.ttf`.

| Theme | Background | Text | Muted | Line | Link |
| --- | --- | --- | --- | --- | --- |
| Night | `#0A0A0A` | `#E8E4D8` | `#8A8A8A` | `#262626` | `#8A8A8A` |
| Light | `#FFFFFF` | `#111111` | `#6F6F6F` | `#D8D8D8` | `#6F6F6F` |
| Sepia | `#F3E9D6` | `#2A2118` | `#7B6A54` | `#D8C7AA` | `#7B6A54` |

The debug highlight color used for the spike overlay is the design highlight
yellow `#F2C94C`; search matches use the same yellow with engine highlight
opacity. The design highlight colors remain readable on all three themes.

## Platform spike results

### Android

Environment: Linux WSL development host, Flutter 3.50.2 / Dart 3.14.2, fresh
`wise_epub_401` AVD (Android 36 `google_apis` x86_64), Android emulator
37.3.10.0 headless with software rendering, debug APK built with
`--dart-define=ENABLE_EPUB_SPIKE=true`. The fixture books were placed in local
app storage/library and opened through the debug-only Book details action.

| Check | Result | Evidence |
| --- | --- | --- |
| Book opens offline from local server | Pass | `reader.epub` opened from `http://127.0.0.1:<port>/reader/<token>`; metadata "The Quiet Slope · Ada Lovelace" and nested TOC entries displayed; zero blocked/script events. |
| Pagination and next/previous pages | Pass | Next moved from 3.3% to 6.7% to 10.0% with page text changing; previous returned to the prior page. |
| CFI restore after closing and reopening | Pass | At page 3 the collapsed CFI `epubcfi(/6/2!/4/8/1:55)` was saved; after back and reopening the spike screen the same page text and CFI returned at 10.0%. |
| TOC navigates to chapter | Pass | Tapping "Chapter 4: The Orchard" moved to section index 3 at 64.5% and displayed the chapter text. |
| Text selection returns text and CFI range | Pass | Long-press selected `once` at section 3; selection event returned text, collapsed start and full range `epubcfi(/6/8!/4/4/1:38)` → `epubcfi(/6/8!/4/4,/1:38,/1:42)`. |
| Debug highlight drawn over selected text | Pass | Highlight added with yellow `#F2C94C`; overlay covered the selected word and `Highlights: 1` appeared. Removing it cleared the overlay and returned `Highlights: 0`. |
| Highlight stays after typography/theme changes | Pass | Changed font size 19→21, line height +0.10, margin Standard→Wide and theme Night→Light; the yellow overlay stayed on the selected word and the chapter/position stayed on the same page. |
| Search returns matches and jumps | Pass | Searching `lantern` returned 6 matches with progress/results/complete events; engine highlighted matches; Match next jumped to a later page occurrence. Clearing search removed search highlights and kept `Highlights: 1`. |
| Scripted fixture does not execute its script | Pass | `scripted.epub` showed "The script did not run…", never changed to SCRIPT RAN, and reported `Script events: 0`. |
| No remote request needed; external requests blocked | Pass | Reading worked with only loopback requests; the scripted fixture's remote image did not load, and tapping its external link produced `Blocked navigation` and stayed in the app. |

Android notes:

- Text selection surfaces the platform's native action mode (Copy, Share,
  Select all, Web search); the engine selection event still fires and the
  spike highlight flow works. Production UI will own its selection affordance.
- The vendored `foliate-js` paginator requires `allow-scripts` on its section
  iframes for event handling (WebKit bug 218086). Script blocking is therefore
  enforced by stripping scripts from section documents, rejecting script
  manifest items in the loader, and adding a section-level CSP with
  `script-src 'none'`; the spike fixture proves this combination blocks both
  inline and linked scripts.
- `flutter_inappwebview` 6.1.5's Android plugin calls
  `getDefaultProguardFile('proguard-android.txt')`, which Android Gradle Plugin
  9.3.1 rejects by default. The pinned plugin is kept and
  `android.r8.proguardAndroidTxt.disallowed=false` is set in
  `client/android/gradle.properties` until the plugin updates its build
  script.
- The spike screen's debug highlight and saved CFI are in-memory proofs only;
  production persistence, panel UI and controllers are later sub-specs and are
  paused by the gate.

### Windows

Environment checked from the WSL development host against the Windows host:

- WebView2 runtime: present (versions `160.0.4443.13` and `160.0.4443.21`).
- .NET SDK: present (`dotnet.exe`), but the NuGet CLI (`nuget`) is not on
  `PATH`.
- Visual Studio: only SQL Server Management Studio's installer component is
  registered; there is no Visual Studio installation with the Desktop
  development with C++ workload, and there is no Windows Flutter SDK
  installation on the host.
- Windows Developer Mode: disabled (`AllowAllTrustedApps = 0`).

Consequences:

- `flutter build windows --debug` could not be run.
- All Windows spike checks are **blocked**, not passed: offline open,
  pagination, CFI restore, TOC navigation, selection, debug highlight across
  typography/theme changes, search, script blocking and external request
  blocking.

## Limitations found

- Fixed-layout, scripted, DRM-protected, media-overlay and TTS EPUBs remain
  out of scope; only reflowable EPUB 2 and EPUB 3 are targeted.
- Continuous scroll mode is not implemented in the spike; it uses the
  paginator's paginated flow.
- The spike stores the last CFI only in memory to prove restore; persistent
  progress and `EpubLocator` storage belong to later sub-specs (405).
- The spike does not have production Style, Search, Bookmarks or Highlights
  panels; later sub-specs own those controls and persistence.
- `view.getCFI` can produce a collapsed CFI on boundary whitespace at the end
  of the previous page. The bridge advances the collapsed anchor to the first
  non-whitespace character on the visible page so restore returns the same
  page text.
- Windows verification is a hard gate and is outstanding.

## Recommended next step

Provision the Windows host with Visual Studio (Desktop development with C++),
NuGet CLI on `PATH`, the WebView2 runtime, Developer Mode and the Windows
Flutter SDK. Re-run the sub-spec 401 Windows build and spike checks before
starting sub-spec 402. If any required Windows check fails, stop again and
revise the stage 400 specs with the owner, considering the pure Dart fallback.
