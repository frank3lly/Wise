# Test fixtures

These files are generated for the Wise project. They contain no third-party
content and are public domain.

- `sample.pdf`: a one-page PDF generated for the project with a small Python
  script. Its information dictionary contains the title "The Quiet Slope", the
  author "Ada Lovelace", a subject and keywords. The page is a simple
  monochrome cover with the text "Wise sample".
- `untitled.pdf`: a one-page PDF with an empty title, used to test the file-name
  fallback.
- `sample.epub`: an EPUB 3 archive generated for the project. It has the title
  "The Quiet Slope", two creators (Ada Lovelace and Grace Hopper), an HTML
  description and a generated JPEG cover.
- `no_cover.epub`: the same EPUB without the cover declaration.
- `encrypted.epub`: the same EPUB with a `META-INF/encryption.xml` declaration,
  used to test that DRM-protected EPUBs are rejected with a clear message. Its
  content is not actually encrypted.
- `reader.pdf`: a twelve-page PDF with selectable text on every page, a nested
  outline (Part One with Chapter 1 and 2, Part Two with Chapter 3 and 4),
  varying page sizes, a page rotated 90 degrees and a page rotated 270
  degrees. The word `needle` appears on pages 4, 9 and 12 for search tests.
- `reader_no_text.pdf`: a one-page image-only PDF with no text operators, used
  to test search and text selection when a PDF has no text layer. Generate or
  regenerate both PDF fixtures with `python3 generate_reader_pdf.py`.
- `reader.epub`: an EPUB 3 archive generated for the EPUB reader engine spike.
  It is reflowable, has five linear spine sections (`text/chapter1.xhtml` to
  `text/chapter5.xhtml`), a nested EPUB 3 navigation document (Part One with
  Chapters 1 and 2, Part Two with Chapters 3, 4 and 5), selectable text in
  every section, a PNG image in Chapter 2, and a PNG cover image declared with
  the `cover-image` property. The known phrase `midnight orchard` appears in
  Chapter 4 and `lantern` appears in Chapters 4 and 5 for search and position
  checks. Its title is "The Quiet Slope" and its author is Ada Lovelace.
- `scripted.epub`: a small EPUB 3 archive whose one section contains an inline
  `<script>`, a linked script manifest item, a `body onload` handler and a
  remote image URL. If any script runs it changes the visible
  `#script-proof` paragraph to `SCRIPT RAN`, sets a body marker and sends a
  `scriptExecuted` event to the bridge. It proves that scripts are blocked and
  does not try to fetch the remote image in a safe reader.
- Generate or regenerate both EPUB fixtures with
  `python3 generate_epub_reader_fixtures.py`.

Regenerate the files with the same structure if the parser fixtures need to
change. Keep the generated covers small; the EPUB parser reads the archive into
memory.
