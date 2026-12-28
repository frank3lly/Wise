# Wise — Design reference v1.0

This folder is the pre-development design reference for Wise. It defines the mark, the asset family, the visual system and a clickable client prototype for Android and Windows. It sits before stage 100 and does not change the domain or API contract.

Open `design/index.html` through a local server:

```sh
python3 -m http.server 8080
```

Then visit <http://localhost:8080/design/>. Opening the file directly also works in most browsers, but the live frames and fonts are more reliable over HTTP.

## What is here

```
design/
  index.html                 design guide and live device stage
  styles.css                 guide styles
  guide.js                   frame fitting and section navigation
  tokens/
    tokens.css               colour, space, radius, type, motion
    tokens.json              machine-readable tokens
  fonts/                     IBM Plex Mono + Literata (OFL)
  custom_icons/              custom UI icon set (44 SVGs + README)
  brand/
    source/                  supplied artwork, clean scene + isolated reader
    elements/                moon, slope, stone, reader
    marks/                   primary mark + one-colour stencils + glyph
    lockups/                 wordmark and horizontal/stacked lockups
    icons/                   app icon, adaptive layers, themed icon, favicon
      png/                   raster sizes + adaptive previews
      wise.ico         Windows icon
    graphics/                splash, social card, poster, pattern
  prototype/
    app.html                 interactive client
    app.css                  client UI
    app.js                   local data + interactions
    screens/                 captured states used in the guide
```

## The idea

The source image is Sisyphus pushing a boulder up a hill against the moon. For a reading app, the image is not decoration. It is the product loop:

- **The moon** — the text. Always there, even when the page is difficult.
- **The slope** — the practice. Reading is a direction, not a destination.
- **The stone** — the book. Attention has weight.
- **The reader** — you. Small against the hill, still pushing.

The tagline is **One more page.** The campaign line is **The hill is the habit.**

## The mark

The supplied SVG was a noisy traced silhouette. It was deconstructed into four shapes, rebuilt as clean geometry, and then reduced into a family. The hill and the reader are straight-segment forms; the moon and the stone are the only round shapes.

- Primary mark: the three-colour scene, cropped to a 120-unit square. Used for the launcher, large avatars and the desktop rail.
- Stencils: a single-colour moon sector with the stone and reader cut out. Used for stamps, placeholders, the themed Android icon and dark surfaces.
- Lockups: horizontal and stacked, with an outlined `WISE` wordmark and the `ONE MORE PAGE.` tagline.
- Elements: the four shapes isolated. Used in the guide, empty states and generated covers.
- Applications: splash, social card, poster and a quiet slope pattern.

Source geometry: 736 × 414 canvas, moon radius 91, stone 35 × 34, slope 9/16, reader 51 units tall. The launcher crop is 120 units. The adaptive icon uses a 170-unit crop so the key content stays inside the Android safe zone.

The full asset list with direct links is in section 01 of the guide.

## Icon exports

- `brand/icons/app-icon.svg` — 1024 master.
- `brand/icons/png/app-icon-1024.png` — 1024 raster.
- `brand/icons/png/app-icon-{512,256,192,144,128,96,72,64,48,32,16}.png` — launcher sizes.
- `brand/icons/app-icon-adaptive-bg.svg` / `-fg.svg` — Android adaptive layers (108 × 108).
- `brand/icons/png/adaptive-*.png` — 432 px exports, plus composition.
- `brand/icons/app-icon-monochrome.svg` — Android 13 themed icon.
- `brand/icons/notification-icon.svg` — 24 px status icon.
- `brand/icons/wise.ico` — Windows multi-size icon.

## Loading screens

The first screen of the app is the dark launch screen with the mark lockup and `ONE MORE PAGE.` — no
supporting copy. Two variants live in `brand/graphics/`:

- `splash-android.svg` — vertical Android variant (1080 × 1920).
- `splash-windows.svg` — horizontal Windows variant (1920 × 1080).

`client/android/app/src/main/res/drawable-nodpi/splash_mark.png` is rendered from the Android variant for the
native launch background, and Android 12+ shows the `ONE MORE PAGE.` branding line. The Flutter client shows
the same composition in `WiseSplashScreen` while the library loads, choosing the Android or Windows layout.

## Custom icon set

`custom_icons/` holds 44 interface icons drawn from the four brand shapes instead of a stock glyph library.
Same system as the prototype's `icon()` helper: 24-unit grid, 1.5 stroke, square caps, miter joins,
`currentColor`, no fills except two stones. The only non-orthogonal angle is the slope, 9 over 16, and the
only round forms are the moon and the stone. Highlights:

- `trash.svg` — the can's top edge and lid are cut at the slope angle.
- `search.svg` — a moon lens with the handle descending at the grade.
- `reading.svg` — the whole mark in miniature for the Reading navigation item.
- `import-digital.svg` / `import-physical.svg` / `scan-isbn.svg` / `page-next.svg` / `page-prev.svg` /
  `capture.svg` / `highlight.svg` — the seven marks for the physical book stage (575): the Import chooser
  tiles, ISBN scanning, physical page turns and page-photo highlight capture.
- Support glyphs complete the family for every chrome action: `arrow-left`, `chevron-left`, `chevron-down`,
  `minus`, `sort`, `star` / `star-filled`, `contents`, `locate`, `copy`, `translate`, `offline`, `alert`,
  `pause`, `check-circle`, `archive`, `bookmark-add`, `all` and `upload`.

The set is displayed in section 02 of the guide. Per-icon notes, drawing rules and porting instructions are
in `custom_icons/README.md`.

## Visual system

### Colour

| Token | Value | Use |
| --- | --- | --- |
| Ink | `#000000` | Chrome, page, rules |
| Paper | `#FFFFFF` | Text, primary buttons |
| Stone | `#4B4B4B` | Sampled from the source artwork |
| Muted | `#8A8A8A` | Metadata, secondary text |
| Line | `#262626` | Borders on ink |
| Line light | `#D8D8D8` | Borders on paper |
| Surface | `#0A0A0A` | Quiet raised cards |
| Sepia | `#F3E9D6` | Optional reading surface |

Annotation colours are reserved for the reading surface: yellow `#F2C94C`, green `#6FCF97`, blue `#56CCF2`, pink `#F28DB2`. They never appear in navigation, buttons or status.

### Type

- **IBM Plex Mono** (400/500/600) for all chrome: section titles, labels, metadata, buttons and numbers.
- **Literata** (400/400 italic) for reading text, book titles and cover typography.
- Type scale: display 46–92, H1 30–48, H2 24, body 14, small 12, meta 10, micro 9. Reader body starts at 19 px with 1.85 line height.
- Both families are OFL. Font files are in `fonts/`. Bundling them in the Flutter app is a stage 100/200 decision.

### Space and shape

Spacing: 4, 8, 12, 16, 24, 32, 48. Radii: 0 and 2. Border: 1 px. No shadows, gradients, glass or decorative illustration in the chrome. Motion: 120/180/320 ms with one ease. The guide respect `prefers-reduced-motion`.

### Layout

- Compact (≤ 719 px): bottom navigation, one-column library rows, 48 px touch targets, reader panels as a bottom sheet.
- Wide (≥ 720 px): navigation rail, 4–6 column shelf, side panel for notes, 700 px reading measure, keyboard shortcuts.
- The reading surface has three temperatures: Night, Light, Sepia. Chrome can remain monochrome while the page changes temperature.

## Prototype

`prototype/app.html` is a single-page, no-build client prototype. It is the same application at both sizes:

- Library with continue card, filter chips, search, sort, generated covers, empty state and import flow.
- Book detail drawer with metadata, progress, description, highlights and a reading action.
- Reader with chapter navigation, notes, style panel, Night/Light/Sepia, type size, line height, highlight + margin note, zen mode and progress.
- Statistics with total time, streak, daily chart (7/30/90), reading heatmap, per-book totals, sessions and time of day.
- Settings with reading surface, type size, storage, sync health, devices and data actions.
- Sync simulation, import simulation, toasts, keyboard shortcuts (`/`, `1–4`, `Z`, `Esc`) and responsive bottom navigation.

The data is illustrative and local. Book covers are generated from the brand system. Imported files are not parsed; the prototype adds a sample volume to show the flow. The reader uses public-domain passages where possible and clearly labels the two original prototype excerpts.

## Mapping to the build

- `lib/design/tokens.dart` — translate `tokens.json`. Keep the stage 100 values; add reader themes and the four highlight colours.
- `lib/app/shell.dart` — rail at ≥ 720, bottom navigation below, selected section preserved.
- `lib/design/theme.dart` — dark chrome first; light/sepia reading themes as reader state, not app theme.
- `lib/shared/widgets/section_scaffold.dart` — page index, title, description, rule, content.
- Reader — a stable locator per format; bottom progress as the only persistent chrome; notes/style as panels.
- Book covers — 1 px rule; preserve imported artwork; missing covers fall back to the four shapes and the book title.
- Icons — launcher and app icons from the SVG family in `brand/icons/`; Windows gets the ICO. Interface glyphs come from `design/custom_icons/` and are already ported to `client/lib/design/wise_icons.dart` (`WiseIcons` / `WiseIcon`), keeping the 1.5 stroke and theme-driven colour.

## Open decisions

1. Final app icon crop: 120 units is bold; 170 units is more legible at 16 px but smaller in the launcher.
2. Default Windows reading surface: the prototype starts on Night.
3. Font bundling and licence review before stage 100 closes; the stage 100 sub-spec currently excludes custom fonts until later.

## Known limits

- This is a design artefact, not production code. It does not import or render real PDF/EPUB files.
- The live frames are same-origin local files; use a local server if a browser restricts `file://` iframes.
- The screenshots in `prototype/screens/` are for review and documentation. They are not marketing assets.
- The original artwork belongs to the owner. The vector rebuild and all derived assets are part of this design reference.
