# Wise — Custom icon set v1.1

Interface icons drawn by the same four shapes as the mark: the moon, the slope, the stone and the reader.
No icon here is a copy of a stock glyph set. Each one borrows a literal element from the app's concept and
puts it where the function of the icon happens — the trash can is cut by the hill, the search handle descends
at the slope, the bookmark's tail is the slope.

## Drawing rules

Every icon follows the same system, so the set reads as one family at any size:

- 24 × 24 unit grid, `1.5` stroke, `fill="none"`, `stroke="currentColor"`.
- `stroke-linecap="square"`, `stroke-linejoin="miter"` — same treatment as the prototype's `icon()` helper.
- The only round forms are the moon and the stone (the two round shapes of the mark). Everything else is
  straight segments, verticals and horizontals.
- The only angle, other than vertical and horizontal, is the slope: **9 over 16** (≈ 29°), the exact grade of
  the hill in the source geometry.
- Fills are reserved for the two stones (`import-physical`, `sync`) and the solid rating star (`star-filled`,
  `star` outlines the same shape); everything else is stroke-only.
- Monochrome. Colour never comes from the icon; it comes from the surface. Dark surfaces invert to paper.

## The icons

One sentence each: what makes it unique, which element it took, and how to use it.

- **library.svg** — Three volumes stand on a 9/16 slope instead of a flat shelf — the hill itself is the shelf — for the Library navigation item and shelf headers.
- **reading.svg** — The whole mark in miniature: the reader figure leaning into the stone on the slope; use it for the Reading navigation item and Continue Reading actions.
- **stats.svg** — The bars' tops all lie on one slope line with the stone resting at the summit; use it for the Statistics navigation item and reading totals.
- **settings.svg** — Two slider rails tilted to the slope with round stones as handles — tuning the practice, not the machine; use it for Settings navigation and reader style controls.
- **search.svg** — The lens is the full moon and the handle descends at exactly the slope angle; use it for search fields in Library, reader search and metadata lookup.
- **plus.svg** — The crossbar of the plus is replaced by a slope through the centre; use it for add-book, add-note and new-highlight actions.
- **import-digital.svg** — A device frame holding the scene itself, moon over slope; the Digital tile of the Import chooser (stage 575).
- **import-physical.svg** — A hardcover volume with the stone set on its cover — a physical book is the stone you carry; the Physical tile of the Import chooser (stage 575).
- **scan-isbn.svg** — A barcode whose bar tops are cut along the slope inside a scan frame; the Android ISBN scan action in the physical import flow (stage 575).
- **trash.svg** — The can's top edge and its lid are both cut at the slope angle — even removal is a descent down the hill; use it for remove-book buttons and delete dialogs.
- **bookmark.svg** — The ribbon's tail is cut by the slope instead of a point; use it for bookmarks and the to-read status.
- **check.svg** — The long arm of the check climbs at exactly 9 over 16 — done is a foothold, not the summit; use it for confirmations and the finished status.
- **close.svg** — One arm of the X is the slope; closing a panel is a return down the hill; use it for close and dismiss controls.
- **chevron-right.svg** — Both arms of the chevron rise and return at the hill's angle; use it for disclosure, list expansion and pagination hints.
- **arrow-right.svg** — The whole arrow lies along the slope pointing up-hill; use it for Continue Reading and forward navigation.
- **page-next.svg** — A stone partway up the slope with the arrowhead at the top — the page turn moves the stone up the hill; the next-page control of the physical reader (stage 575).
- **page-prev.svg** — The same slope with the arrowhead at the bottom — the stone rolls back; the previous-page control of the physical reader (stage 575).
- **highlight.svg** — A pen laying a band of slope across the page; use it for highlight actions, the highlight colour picker and physical highlight capture (stage 575).
- **note.svg** — A page with a margin rule and one slope line written in the margin; use it for margin notes and the notes panel.
- **clock.svg** — The face is the moon and the hands sit at the angle of the climb and the return; use it for reading sessions and time-of-day statistics.
- **sync.svg** — The eternal loop as two arcs with the filled stone rolling through the gap; use it for sync health in Settings.
- **zen.svg** — Nothing but the moon over the slope; use it for Zen mode in the reader.
- **type.svg** — A letter A whose crossbar lies at the hill's angle; use it for the type and size panel in the reader.
- **edit.svg** — A pen above a line already laid at the slope angle; use it for rename, edit-note and edit-highlight actions.
- **capture.svg** — A camera whose lens is the moon; the Android page-photo capture action for physical highlights (stage 575).
- **arrow-left.svg** — The slope arrow mirrored to point down-hill: the return; use it for back actions and leaving the reader.
- **chevron-left.svg** — The slope chevron mirrored to point back; use it for previous-page and back-panel controls.
- **chevron-down.svg** — The slope chevron turned toward the shelf; use it for dropdowns and expanded contents rows.
- **minus.svg** — A single level rule, the counterweight to the plus; use it for zoom out and decreasing type size or line height.
- **sort.svg** — Three shelf lines whose lengths step down like the slope; use it for the library sort control.
- **star.svg** — An outlined star in the same miter geometry as the hillside; use it for unrated states in the rating row.
- **star-filled.svg** — The same star filled solid; use it for the chosen rating.
- **contents.svg** — Three chapter lines that shorten at the slope, each with a margin tick; use it for the reader Contents tab and outline rows.
- **locate.svg** — The moon as a target with four ticks; use it for jump-to-location actions in search and highlights.
- **copy.svg** — Two stacked pages, the back one offset like a fresh leaf; use it for copying selected text and translations.
- **translate.svg** — An A whose crossbar lies on the slope beside a T — two tongues, one page; use it for the selection Translate action.
- **offline.svg** — The moon struck through — the text is still here, the signal is not; use it for offline states in dictionary and translation.
- **alert.svg** — The hill seen as a warning triangle with a square exclamation mark; use it for lookup errors.
- **pause.svg** — A moon face without hands — two bars hold the page; use it for the paused reading status.
- **check-circle.svg** — The slope check held inside a circle; use it for the finished reading status.
- **archive.svg** — A closed box with a lid rule and one handle rule — set aside; use it for the abandoned reading status.
- **bookmark-add.svg** — The slope-tailed bookmark with a plus at its shoulder; use it for adding a bookmark.
- **all.svg** — Four square shelves, no index numbers — the whole library; use it for the All status filter.
- **upload.svg** — An arrow climbing the slope out of an open tray — bring a book in; use it for import dropzones.

## Physical books (stage 575)

Seven icons exist because of the physical book stage: `import-digital` and `import-physical` for the two tiles
of the Import chooser, `scan-isbn` for Android barcode scanning, `page-next` and `page-prev` for the physical
reading surface, and `capture` plus `highlight` for page-photo highlight capture. They follow the stage rule
of staying quiet: they only appear inside the Import chooser, the physical import flow and the physical
reader surface, never as new labels or panes elsewhere.

## How to use

- **Design guide** — the set is displayed in section 02 of `design/index.html` for review.
- **Web prototype** — the `ICONS` map in `design/prototype/app.js` carries these markup paths; the `icon()`
  helper applies the same stroke rules.
- **Flutter client** — `client/lib/design/wise_icons.dart` exposes `WiseIcons` and `WiseIcon(WiseIcons.name,
  size: …)`, painted with `CustomPainter` from these exact paths. Every app icon uses this set.
- **Sizes** — drawn for 16–24 px; the Import chooser renders them at 56–64 px, which the simple geometry
  survives without adjustment.
- **Colour** — always `currentColor`. On ink surfaces the icon is paper; on paper it is ink. The only filled
  shapes are the two stones and the solid rating star noted above.
