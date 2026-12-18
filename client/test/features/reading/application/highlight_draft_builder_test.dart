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

  ReaderSelectionRange epubRange({
    String cfi = 'epubcfi(/6/4!/4/2/1:0)',
    String? cfiRange = 'epubcfi(/6/4!/4/2,/1:0,/1:8)',
    int chapterIndex = 1,
    String text = 'Selected line',
  }) {
    return ReaderSelectionRange(
      locator: EpubLocator(
        cfi: cfi,
        cfiRange: cfiRange,
        chapterIndex: chapterIndex,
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

  test('ignores PDF ranges without text or rectangles', () {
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

  test(
    'converts an EPUB selection into one draft without rectangles or zoom',
    () {
      final locator = EpubLocator(
        cfi: 'epubcfi(/6/8!/4/2/1:3)',
        cfiRange: 'epubcfi(/6/8!/4/2,/1:3,/1:18)',
        chapterIndex: 3,
        scrollOffset: 12,
      );
      final selection = ReaderSelection([
        ReaderSelectionRange(locator: locator, text: '  A selected phrase  '),
      ]);

      final drafts = highlightDraftsFromSelection(
        selection: selection,
        color: HighlightColor.green,
        note: 'A note',
        zoom: 2,
      );

      expect(drafts, hasLength(1));
      final draft = drafts.single;
      expect(draft.locator, locator);
      expect(draft.locator, isA<EpubLocator>());
      expect((draft.locator as EpubLocator).cfiRange, locator.cfiRange);
      expect((draft.locator as EpubLocator).chapterIndex, 3);
      expect(draft.text, 'A selected phrase');
      expect(draft.color, HighlightColor.green);
      expect(draft.note, 'A note');
    },
  );

  test('ignores EPUB ranges without text or a CFI range', () {
    final selection = ReaderSelection([
      epubRange(text: '   '),
      epubRange(cfiRange: null, text: 'Missing range'),
      epubRange(cfi: 'epubcfi(/6/4!/4/2)', text: 'Valid'),
    ]);

    final drafts = highlightDraftsFromSelection(
      selection: selection,
      color: HighlightColor.pink,
    );

    expect(drafts, hasLength(1));
    expect(drafts.single.text, 'Valid');
    expect((drafts.single.locator as EpubLocator).chapterIndex, 1);
    expect(drafts.single.color, HighlightColor.pink);
  });

  test('keeps valid PDF and EPUB drafts in order and drops invalid ones', () {
    final selection = ReaderSelection([
      range(page: 2, text: 'Pdf quote'),
      epubRange(text: '   '),
      epubRange(text: 'Epub quote', chapterIndex: 4),
      range(page: 3, text: 'No rects', withRects: false),
      epubRange(cfiRange: null, text: 'No range'),
      range(page: 4, text: 'Later pdf'),
    ]);

    final drafts = highlightDraftsFromSelection(
      selection: selection,
      color: HighlightColor.yellow,
      zoom: 1.5,
    );

    expect(drafts, hasLength(3));
    expect(drafts.map((draft) => draft.text), [
      'Pdf quote',
      'Epub quote',
      'Later pdf',
    ]);
    expect(drafts[0].locator, isA<PdfLocator>());
    expect(drafts[1].locator, isA<EpubLocator>());
    expect(drafts[2].locator, isA<PdfLocator>());
    expect((drafts[2].locator as PdfLocator).zoom, 1.5);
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
