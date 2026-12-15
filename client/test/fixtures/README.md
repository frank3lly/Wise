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

Regenerate the files with the same structure if the parser fixtures need to
change. Keep the generated covers small; the EPUB parser reads the archive into
memory.
