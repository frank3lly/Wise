import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/application/highlight_draft_builder.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

void main() {
  ReaderSelectionRange range({
    required int page,
    required String text,
    bool withRects = true,
    double firstX = 0.2,
    double firstY = 0.3,
  }) {
    return ReaderSelectionRange(
      locator: PdfLocator(
        page: page,
        offsetX: 0,
        offsetY: 0,
        zoom: 1,
        rects: withRects
            ? [
                NormalizedRect(x: firstX, y: firstY, width: 0.4, height: 0.05),
                NormalizedRect(
                  x: firstX + 0.05,
                  y: firstY + 0.1,
                  width: 0.3,
                  height: 0.05,
                ),
              ]
            : const [],
      ),
      text: text,
    );
  }

  test('converts a multi-page selection into one draft per valid page', () {
    final selection = ReaderSelection([
      range(page: 2, text: '  First line  ', firstX: 0.15, firstY: 0.25),
      range(page: 3, text: 'Second line', firstX: 0.4, firstY: 0.5),
    ]);

    final drafts = highlightDraftsFromSelection(
      selection: selection,
      color: HighlightColor.blue,
      note: '  keep  ',
      zoom: 1.75,
    );

    expect(drafts, hasLength(2));
    expect(drafts[0].text, 'First line');
    expect(drafts[0].note, '  keep  ');
    expect(drafts[0].color, HighlightColor.blue);
    final first = drafts[0].locator as PdfLocator;
    expect(first.page, 2);
    expect(first.offsetX, closeTo(0.15, 1e-9));
    expect(first.offsetY, closeTo(0.25, 1e-9));
    expect(first.zoom, 1.75);
    expect(first.rects, hasLength(2));

    final second = drafts[1].locator as PdfLocator;
    expect(second.page, 3);
    expect(second.offsetX, closeTo(0.4, 1e-9));
    expect(second.offsetY, closeTo(0.5, 1e-9));
    expect(drafts[1].text, 'Second line');
  });

  test('ignores ranges without text or rectangles', () {
    final selection = ReaderSelection([
      range(page: 1, text: '   '),
      range(page: 2, text: 'No rects', withRects: false),
      range(page: 3, text: 'Valid'),
    ]);

    final drafts = highlightDraftsFromSelection(
      selection: selection,
      color: HighlightColor.yellow,
    );
    expect(drafts, hasLength(1));
    expect((drafts.single.locator as PdfLocator).page, 3);
    expect(drafts.single.text, 'Valid');
    expect((drafts.single.locator as PdfLocator).zoom, 1);
  });

  test('highlight draft emptiness depends on the locator format', () {
    final pdfWithRects = HighlightDraft(
      locator: PdfLocator(
        page: 1,
        offsetX: 0,
        offsetY: 0,
        zoom: 1,
        rects: [NormalizedRect(x: 0.1, y: 0.2, width: 0.3, height: 0.04)],
      ),
      color: HighlightColor.yellow,
    );
    final emptyPdf = HighlightDraft(
      locator: PdfLocator(page: 1, offsetX: 0, offsetY: 0, zoom: 1),
      color: HighlightColor.yellow,
    );
    final epubWithRange = HighlightDraft(
      locator: EpubLocator(
        cfi: 'epubcfi(/6/2!/4/2)',
        cfiRange: 'epubcfi(/6/2!/4/2,/1:0,/1:5)',
        chapterIndex: 0,
      ),
      color: HighlightColor.green,
    );
    final epubWithoutRange = HighlightDraft(
      locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
      color: HighlightColor.green,
    );

    expect(pdfWithRects.isEmpty, isFalse);
    expect(emptyPdf.isEmpty, isTrue);
    expect(epubWithRange.isEmpty, isFalse);
    expect(epubWithoutRange.isEmpty, isTrue);
  });

  test('clamps bounding offsets through the locator model', () {
    final selection = ReaderSelection([
      ReaderSelectionRange(
        locator: PdfLocator(
          page: 1,
          offsetX: 0,
          offsetY: 0,
          zoom: 1,
          rects: [NormalizedRect(x: 0.6, y: 0.7, width: 0.4, height: 0.3)],
        ),
        text: 'Edge',
      ),
    ]);
    final drafts = highlightDraftsFromSelection(
      selection: selection,
      color: HighlightColor.pink,
    );
    final locator = drafts.single.locator as PdfLocator;
    expect(locator.offsetX, closeTo(0.6, 1e-9));
    expect(locator.offsetY, closeTo(0.7, 1e-9));
    expect(locator.rects.single.right, lessThanOrEqualTo(1));
    expect(locator.rects.single.bottom, lessThanOrEqualTo(1));
  });
}
