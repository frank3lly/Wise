import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_document_controller.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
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
      );
      await pumpEventQueue();

      final position = controller.position!;
      final result = position.locator as EpubLocator;
      expect(result.cfi, 'epubcfi(/6/8!/4/2)');
      expect(result.cfiRange, isNull);
      expect(result.chapterIndex, 3);
      expect(result.scrollOffset, 0);
      expect(position.percent, 1.0);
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
