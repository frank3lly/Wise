import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_document_controller.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/library/domain/book_format.dart';

import '../../../helpers/fake_epub_bridge.dart';

EpubLocator locator({String cfi = 'epubcfi(/6/2!/4/2)', int chapterIndex = 0}) {
  return EpubLocator(cfi: cfi, chapterIndex: chapterIndex, scrollOffset: 0);
}

void main() {
  late FakeEpubEngineBridge bridge;
  late EpubDocumentController controller;

  EpubDocumentController makeController({String? bookUrl}) {
    return EpubDocumentController(
      filePath: 'books/book.epub',
      bridge: bridge,
      bookUrl: bookUrl,
    );
  }

  setUp(() {
    bridge = FakeEpubEngineBridge();
  });

  tearDown(() {
    controller.dispose();
  });

  test('opens the book URL and becomes ready after ready event', () async {
    controller = makeController();
    await pumpEventQueue();

    expect(controller.format, BookFormat.epub);
    expect(controller.pageCount, isNull);
    expect(controller.isReady, isFalse);
    expect(bridge.openBookCalls, [bridge.bookUri.toString()]);

    bridge.emitReady(
      toc: const [
        EpubTocEntry(
          label: 'Part One',
          href: 'text/chapter1.xhtml',
          children: [
            EpubTocEntry(label: 'Chapter 1', href: 'text/chapter1.xhtml'),
            EpubTocEntry(label: 'Chapter 2'),
          ],
        ),
      ],
    );
    await pumpEventQueue();

    expect(controller.isReady, isTrue);
    final outline = await controller.loadOutline();
    expect(outline, hasLength(1));
    expect(outline.single.title, 'Part One');
    expect(outline.single.destination, 'text/chapter1.xhtml');
    expect(outline.single.children[0].destination, 'text/chapter1.xhtml');
    expect(outline.single.children[1].canJump, isFalse);
  });

  test('passes the stored page count when opening the book', () async {
    controller = EpubDocumentController(
      filePath: 'books/book.epub',
      bridge: bridge,
      initialPageCount: 240,
    );
    await pumpEventQueue();

    expect(bridge.openBookPageCounts, [240]);
    expect(bridge.openBookCalls, [bridge.bookUri.toString()]);
  });

  test('returns an empty outline when the book has no TOC', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady(toc: const []);
    await pumpEventQueue();

    expect(await controller.loadOutline(), isEmpty);
  });

  test(
    'converts relocated events to EpubLocator positions and commits',
    () async {
      controller = makeController();
      await pumpEventQueue();
      bridge.emitReady();
      await pumpEventQueue();

      final positions = <int>[];
      final subscription = controller.positionStream.listen((position) {
        expect(position.locator, isA<EpubLocator>());
        final locator = position.locator as EpubLocator;
        positions.add(locator.chapterIndex);
      });
      var commits = 0;
      final commitSubscription = controller.positionCommitStream.listen((_) {
        commits++;
      });

      bridge.emitRelocated(
        cfi: 'epubcfi(/6/8!/4/2)',
        sectionIndex: 3,
        fraction: 2.5,
        tocLabel: 'Chapter 4: The Orchard',
        page: 12,
        pageCount: 240,
      );
      await pumpEventQueue();

      final position = controller.position!;
      final result = position.locator as EpubLocator;
      expect(result.cfi, 'epubcfi(/6/8!/4/2)');
      expect(result.cfiRange, isNull);
      expect(result.chapterIndex, 3);
      expect(result.scrollOffset, 0);
      expect(position.percent, 1.0);
      expect(position.page, 12);
      expect(position.pageCount, 240);
      expect(controller.currentChapterLabel, 'Chapter 4: The Orchard');
      expect(controller.canGoNext, isFalse);
      expect(controller.canGoPrevious, isTrue);
      expect(positions, [3]);
      expect(commits, 1);

      bridge.emitRelocated(fraction: -0.5, sectionIndex: 0);
      await pumpEventQueue();
      expect(controller.position!.percent, 0.0);
      expect(controller.canGoNext, isTrue);
      expect(controller.canGoPrevious, isFalse);

      await subscription.cancel();
      await commitSubscription.cancel();
    },
  );

  test('ignores malformed relocated CFIs and unsupported events', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    final events = <EpubEngineEvent>[];
    final subscription = bridge.events.listen(events.add);
    bridge.emitEvent(
      const EpubEngineRelocated(
        cfi: 'not-a-cfi',
        sectionIndex: 0,
        fraction: 0.5,
      ),
    );
    bridge.emitError('ignored error');
    await pumpEventQueue();

    expect(controller.position, isNull);
    expect(controller.lastError, 'ignored error');
    await subscription.cancel();
  });

  test('restores an EpubLocator queued before ready', () async {
    controller = makeController();
    await pumpEventQueue();
    final saved = locator(cfi: 'epubcfi(/6/8!/4/1:55)', chapterIndex: 3);

    var completed = false;
    final future = controller.restore(saved).then((_) => completed = true);
    await pumpEventQueue();
    expect(completed, isFalse);
    expect(bridge.goToCalls, isEmpty);

    bridge.emitReady();
    await pumpEventQueue();
    await future;
    expect(completed, isTrue);
    expect(bridge.goToCalls, [saved.cfi]);

    await controller.restore(locator(cfi: 'epubcfi(/6/4!/4/2)'));
    expect(bridge.goToCalls, [saved.cfi, 'epubcfi(/6/4!/4/2)']);
  });

  test('restores after ready and catches invalid CFI failures', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();
    bridge.failGoTo = true;
    await expectLater(
      controller.restore(locator(cfi: 'epubcfi(/6/12!/4/2)')),
      completes,
    );
    expect(bridge.goToCalls, ['epubcfi(/6/12!/4/2)']);

    bridge.emitError('Could not resolve target', command: 'goTo');
    await pumpEventQueue();
    expect(controller.position, isNull);
    expect(controller.lastError, 'Could not resolve target');
  });

  test('ignores non-EPUB locators during restore', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    await controller.restore(
      PdfLocator(page: 2, offsetX: 0, offsetY: 0, zoom: 1),
    );
    expect(bridge.goToCalls, isEmpty);
  });

  test('navigates through outline, pages and fractions', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady(
      toc: const [EpubTocEntry(label: 'Chapter 4', href: 'text/ch4.xhtml')],
    );
    await pumpEventQueue();
    bridge.emitRelocated(fraction: 0.5);
    await pumpEventQueue();

    await controller.goToOutline(
      const ReaderOutlineEntry(
        title: 'Chapter 4',
        destination: 'text/ch4.xhtml',
      ),
    );
    await controller.goToOutline(
      const ReaderOutlineEntry(title: 'No destination'),
    );
    expect(bridge.goToCalls, ['text/ch4.xhtml']);

    await controller.nextPage();
    await controller.previousPage();
    await controller.goToFraction(2);
    await controller.goToFraction(double.nan);
    expect(bridge.nextPageCalls, 1);
    expect(bridge.previousPageCalls, 1);
    expect(bridge.goToFractionCalls, [1.0]);
    expect(controller.canGoNext, isTrue);
    expect(controller.canGoPrevious, isTrue);
  });

  test('sends style commands and keeps the current CFI on restyle', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();
    bridge.emitRelocated(
      cfi: 'epubcfi(/6/8!/4/2)',
      sectionIndex: 3,
      fraction: 0.65,
    );
    await pumpEventQueue();
    final before = controller.position!.locator;

    for (final theme in ReaderTheme.values) {
      final style = EpubReaderStyle.fromPreferences(
        ReaderPreferences(
          fontSize: 22,
          lineHeight: 1.6,
          margin: ReaderMargin.wide,
          theme: theme,
        ),
      );
      await controller.applyStyle(style);
      expect(controller.currentStyle, style);
      expect(controller.position!.locator, before);
    }
    expect(bridge.applyStyleCalls, hasLength(ReaderTheme.values.length));
    expect(bridge.applyStyleCalls.last.margin, ReaderMargin.wide);
    expect(bridge.applyStyleCalls.last.fontSize, 22);
    expect(bridge.applyStyleCalls.last.lineHeight, 1.6);
    expect(bridge.applyStyleCalls.last.fontFamily, 'Literata');
    expect(bridge.goToCalls, isEmpty);
  });

  test('creates an engine-backed EPUB search session', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    final session = controller.createSearchSession();
    session.start('lantern');
    await pumpEventQueue();
    expect(bridge.searchCalls, ['lantern']);
    expect(session.isSearching, isTrue);
    expect(session.searchingPageNumber, isNull);
    expect(session.totalPageCount, isNull);
    session.clear();
    await pumpEventQueue();
    expect(bridge.clearSearchCalls, 1);
    session.dispose();
    expect(bridge.clearSearchCalls, greaterThanOrEqualTo(2));
  });

  test('has empty selection and deselects through the bridge', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    expect(controller.selection, isNull);
    final seen = <ReaderSelection?>[];
    final subscription = controller.selectionStream.listen(seen.add);
    await controller.clearSelection();
    expect(bridge.deselectCalls, 1);
    await pumpEventQueue();
    expect(seen, isEmpty);
    await subscription.cancel();
  });

  test(
    'maps selection events to a ReaderSelection with an EPUB locator',
    () async {
      controller = makeController();
      await pumpEventQueue();
      bridge.emitReady();
      await pumpEventQueue();

      final seen = <ReaderSelection?>[];
      final subscription = controller.selectionStream.listen(seen.add);
      bridge.emitEvent(
        const EpubEngineSelection(
          text: '  Hello world  ',
          cfi: 'epubcfi(/6/8!/4/2/1:0)',
          cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
          sectionIndex: 3,
        ),
      );
      await pumpEventQueue();

      final selection = controller.selection!;
      expect(seen, [selection]);
      expect(selection.text, 'Hello world');
      final range = selection.ranges.single;
      expect(range.text, 'Hello world');
      final locator = range.locator as EpubLocator;
      expect(locator.cfi, 'epubcfi(/6/8!/4/2/1:0)');
      expect(locator.cfiRange, 'epubcfi(/6/8!/4/2,/1:0,/1:11)');
      expect(locator.chapterIndex, 3);
      expect(locator.scrollOffset, 0);
      expect(locator.chapterIndex, 3);
      await subscription.cancel();
    },
  );

  test('forwards custom selection handle adjustments to the bridge', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    await controller.adjustSelection('end', 120.5, 240.25);
    await controller.adjustSelection('start', 10, 20, allowPageTurn: false);
    expect(bridge.adjustSelectionCalls, [
      ('end', 120.5, 240.25),
      ('start', 10.0, 20.0),
    ]);
    expect(bridge.adjustSelectionAllowPageTurnCalls, [true, false]);
  });

  test('resolves chapter labels for requested CFIs', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    final future = controller.resolveChapterLabels([
      'epubcfi(/6/8!/4/2/1:0)',
      'epubcfi(/6/10!/4/2/1:0)',
    ]);
    await pumpEventQueue();
    expect(bridge.resolveChapterLabelsCalls, hasLength(1));
    expect(bridge.resolveChapterLabelsCalls.single.$1, [
      'epubcfi(/6/8!/4/2/1:0)',
      'epubcfi(/6/10!/4/2/1:0)',
    ]);
    final requestId = bridge.resolveChapterLabelsCalls.single.$2;
    bridge.emitChapterLabels({
      'epubcfi(/6/8!/4/2/1:0)': 'Chapter III',
      'epubcfi(/6/10!/4/2/1:0)': null,
    }, requestId: requestId);

    expect(await future, {'epubcfi(/6/8!/4/2/1:0)': 'Chapter III'});
  });

  test('forwards desktop pointer edges to the reader', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();
    final edges = <String>[];
    final subscription = controller.pointerEdgeStream.listen(
      (event) => edges.add(event.edge),
    );

    bridge.emitPointerEdge('top');
    bridge.emitPointerEdge('bottom');
    await pumpEventQueue();

    expect(edges, ['top', 'bottom']);
    await subscription.cancel();
  });

  test('clears the selection through deselect and emits null', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();
    final seen = <ReaderSelection?>[];
    final subscription = controller.selectionStream.listen(seen.add);
    bridge.emitEvent(
      const EpubEngineSelection(
        text: 'Selected',
        cfi: 'epubcfi(/6/8!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:8)',
        sectionIndex: 3,
      ),
    );
    await pumpEventQueue();
    expect(controller.selection, isNotNull);

    await controller.clearSelection();
    await pumpEventQueue();
    expect(bridge.deselectCalls, 1);
    expect(controller.selection, isNull);
    expect(seen.last, isNull);

    bridge.emitEvent(const EpubEngineSelection(text: ''));
    await pumpEventQueue();
    expect(controller.selection, isNull);
    expect(seen, hasLength(2));
    await subscription.cancel();
  });

  test(
    'ignores malformed or empty selections and clears on empty event',
    () async {
      controller = makeController();
      await pumpEventQueue();
      bridge.emitReady();
      await pumpEventQueue();
      final seen = <ReaderSelection?>[];
      final subscription = controller.selectionStream.listen(seen.add);

      for (final event in const [
        EpubEngineSelection(text: ''),
        EpubEngineSelection(text: '   '),
        EpubEngineSelection(
          text: 'Missing range',
          cfi: 'epubcfi(/6/8!/4/2/1:0)',
          sectionIndex: 3,
        ),
        EpubEngineSelection(
          text: 'Missing cfi',
          cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:8)',
          sectionIndex: 3,
        ),
        EpubEngineSelection(
          text: 'Bad cfi',
          cfi: 'not-a-cfi',
          cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:8)',
          sectionIndex: 3,
        ),
      ]) {
        bridge.emitEvent(event);
      }
      await pumpEventQueue();
      expect(controller.selection, isNull);
      expect(seen, isEmpty);

      bridge.emitEvent(
        const EpubEngineSelection(
          text: 'Valid',
          cfi: 'epubcfi(/6/8!/4/2/1:0)',
          cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:5)',
          sectionIndex: 3,
        ),
      );
      await pumpEventQueue();
      expect(controller.selection, isNotNull);

      bridge.emitEvent(
        const EpubEngineSelection(
          text: '',
          cfi: 'epubcfi(/6/8!/4/2/1:0)',
          cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:5)',
          sectionIndex: 3,
        ),
      );
      await pumpEventQueue();
      expect(controller.selection, isNotNull);

      bridge.emitEvent(const EpubEngineSelection(text: ''));
      await pumpEventQueue();
      expect(controller.selection, isNull);
      expect(seen, hasLength(2));
      await subscription.cancel();
    },
  );

  test('reports rejected selections through a stream', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();
    final messages = <String>[];
    final subscription = controller.selectionRejectedStream.listen(
      messages.add,
    );

    bridge.emitEvent(
      const EpubEngineSelectionRejected(
        message: 'Select text within one chapter to highlight it.',
      ),
    );
    await pumpEventQueue();

    expect(messages, ['Select text within one chapter to highlight it.']);
    await subscription.cancel();
  });

  test(
    'sends persistent highlight annotations on add, color edit and delete',
    () async {
      controller = makeController();
      await pumpEventQueue();
      final locator = EpubLocator(
        cfi: 'epubcfi(/6/4!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
        chapterIndex: 1,
      );
      final added = Highlight(
        id: 'h1',
        bookId: 'book',
        locator: locator,
        sortIndex: 1,
        color: HighlightColor.yellow,
        text: 'quote',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      controller.setHighlights([added]);
      await pumpEventQueue();
      expect(bridge.setAnnotationsCalls, isEmpty);

      bridge.emitReady();
      await pumpEventQueue();
      expect(bridge.setAnnotationsCalls, hasLength(1));
      final firstPayload = bridge.setAnnotationsCalls.single;
      expect(firstPayload, hasLength(1));
      expect(firstPayload.single.toJson(), {
        'id': 'h1',
        'cfiRange': 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
        'color': 'yellow',
      });

      final edited = Highlight(
        id: 'h1',
        bookId: 'book',
        locator: locator,
        sortIndex: 1,
        color: HighlightColor.green,
        text: 'quote',
        note: 'edited',
        createdAt: added.createdAt,
        updatedAt: DateTime.utc(2026, 1, 2),
      );
      controller.setHighlights([edited]);
      await pumpEventQueue();
      expect(bridge.setAnnotationsCalls, hasLength(2));
      expect(
        bridge.setAnnotationsCalls.last.single.color,
        HighlightColor.green,
      );
      expect(
        bridge.setAnnotationsCalls.last.single.toJson(),
        containsPair('color', 'green'),
      );

      controller.setHighlights(const []);
      await pumpEventQueue();
      expect(bridge.setAnnotationsCalls, hasLength(3));
      expect(bridge.setAnnotationsCalls.last, isEmpty);
    },
  );

  test('ignores non-EPUB and range-less highlights in annotations', () async {
    controller = makeController();
    await pumpEventQueue();
    final withRange = EpubLocator(
      cfi: 'epubcfi(/6/4!/4/2/1:0)',
      cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
      chapterIndex: 1,
    );
    final withoutRange = EpubLocator(
      cfi: 'epubcfi(/6/6!/4/2/1:0)',
      chapterIndex: 2,
    );
    controller.setHighlights([
      Highlight(
        id: 'pdf',
        bookId: 'book',
        locator: PdfLocator(page: 2, offsetX: 0, offsetY: 0, zoom: 1),
        sortIndex: 2,
        color: HighlightColor.blue,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      Highlight(
        id: 'epub-range',
        bookId: 'book',
        locator: withRange,
        sortIndex: 1,
        color: HighlightColor.pink,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      Highlight(
        id: 'epub-bookmark',
        bookId: 'book',
        locator: withoutRange,
        sortIndex: 2,
        color: HighlightColor.yellow,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    ]);
    bridge.emitReady();
    await pumpEventQueue();

    expect(bridge.setAnnotationsCalls.last, hasLength(1));
    expect(bridge.setAnnotationsCalls.last.single.id, 'epub-range');
    expect(bridge.setAnnotationsCalls.last.single.color, HighlightColor.pink);
  });

  test('maps annotation taps back to highlights by id or CFI range', () async {
    controller = makeController();
    await pumpEventQueue();
    final first = Highlight(
      id: 'first',
      bookId: 'book',
      locator: EpubLocator(
        cfi: 'epubcfi(/6/4!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
        chapterIndex: 1,
      ),
      sortIndex: 1,
      color: HighlightColor.yellow,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final second = Highlight(
      id: 'second',
      bookId: 'book',
      locator: EpubLocator(
        cfi: 'epubcfi(/6/6!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/6!/4/2,/1:0,/1:6)',
        chapterIndex: 2,
      ),
      sortIndex: 2,
      color: HighlightColor.blue,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    controller.setHighlights([first, second]);
    bridge.emitReady();
    await pumpEventQueue();
    final taps = <Highlight>[];
    final subscription = controller.highlightTapStream.listen(taps.add);

    bridge.emitEvent(
      const EpubEngineAnnotationTap(
        cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
        color: null,
        sectionIndex: 1,
      ),
    );
    bridge.emitEvent(
      const EpubEngineAnnotationTap(
        id: 'second',
        cfiRange: 'epubcfi(/6/6!/4/2,/1:0,/1:6)',
        color: null,
        sectionIndex: 2,
      ),
    );
    bridge.emitEvent(
      const EpubEngineAnnotationTap(
        cfiRange: 'epubcfi(/6/99!/4/2,/1:0,/1:2)',
        color: null,
      ),
    );
    await pumpEventQueue();

    expect(taps.map((highlight) => highlight.id), ['first', 'second']);
    await subscription.cancel();
  });

  test('clearing search does not replace user annotations', () async {
    controller = makeController();
    await pumpEventQueue();
    final highlight = Highlight(
      id: 'h1',
      bookId: 'book',
      locator: EpubLocator(
        cfi: 'epubcfi(/6/4!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
        chapterIndex: 1,
      ),
      sortIndex: 1,
      color: HighlightColor.yellow,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    controller.setHighlights([highlight]);
    bridge.emitReady();
    await pumpEventQueue();
    expect(bridge.setAnnotationsCalls, hasLength(1));

    final session = controller.createSearchSession();
    session.start('lantern');
    await pumpEventQueue();
    session.clear();
    await pumpEventQueue();

    expect(bridge.clearSearchCalls, 1);
    expect(bridge.setAnnotationsCalls, hasLength(1));
    expect(bridge.setAnnotationsCalls.single.single.id, 'h1');
    session.dispose();
  });

  test('closes bridge and ignores events after dispose', () async {
    controller = makeController();
    await pumpEventQueue();
    bridge.emitReady();
    await pumpEventQueue();

    controller.dispose();
    expect(bridge.disposeCalls, 1);
    expect(bridge.disposed, isTrue);
    expect(controller.isReady, isFalse);
    bridge.emitClosed(reason: 'test');
    await pumpEventQueue();
    expect(controller.position, isNull);
  });
}
