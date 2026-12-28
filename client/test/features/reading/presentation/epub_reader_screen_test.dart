import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_details.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/reading/data/dictionary_service.dart';
import 'package:wise/features/reading/data/epub_document_controller.dart';
import 'package:wise/features/reading/data/reader_preferences_repository.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/domain/reader_document_controller.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';
import 'package:wise/features/reading/domain/reading_progress.dart';
import 'package:wise/features/reading/presentation/highlight_colors.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';

import 'package:wise/features/reading/application/reading_session_tracker.dart';

import '../../../helpers/fake_dictionary_service.dart';
import '../../../helpers/fake_epub_bridge.dart';
import '../../../helpers/fake_epub_reader.dart';
import '../../../helpers/fake_timers.dart';
import '../../../helpers/reading_session_tracker_test_support.dart';
import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;
  late ReaderRepository readerRepository;
  late FakeEpubDocumentController fakeEpub;
  late FakeDictionaryService dictionaryService;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_epub_reader_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    readerRepository = ReaderRepository(database, clock: clock.call);
    fakeEpub = FakeEpubDocumentController();
    dictionaryService = FakeDictionaryService();
  });

  tearDown(() async {
    if (!fakeEpub.disposed) fakeEpub.dispose();
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<void> seedEpub({
    String id = 'book',
    String title = 'The Quiet Slope',
    bool writeFile = true,
  }) async {
    final relativePath = 'books/$id.epub';
    await repository.insertImportedBook(
      id: id,
      title: title,
      authors: const ['Ada Lovelace'],
      format: BookFormat.epub,
      fileHash: 'a' * 64,
      fileSize: 100,
      filePath: relativePath,
    );
    if (writeFile) {
      final file = storage.resolve(relativePath);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync([1, 2, 3]);
    }
  }

  Widget readerApp(
    String bookId, {
    ReaderRepository? progressRepository,
    ReaderPreferencesRepository? preferencesRepository,
    ReaderDocumentController Function(BookDetails, String)? controllerFactory,
    ReaderSurfaceBuilder? surfaceBuilder,
    ReadingSessionTrackerFactory? sessionTrackerFactory,
    DictionaryService? dictionaryServiceOverride,
    TargetPlatform? platform,
  }) {
    final router = GoRouter(
      initialLocation: '/reader/$bookId',
      routes: [
        GoRoute(
          path: '/reader/:bookId',
          builder: (context, state) =>
              ReaderScreen(bookId: state.pathParameters['bookId']!),
        ),
        GoRoute(
          path: '/library',
          builder: (context, state) =>
              const Scaffold(body: Text('Library route')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        bookRepositoryProvider.overrideWithValue(repository),
        bookStorageProvider.overrideWith((ref) => storage),
        readerRepositoryProvider.overrideWithValue(
          progressRepository ?? readerRepository,
        ),
        readingSessionTrackerFactoryProvider.overrideWithValue(
          sessionTrackerFactory ??
              createTestSessionTrackerFactory(clock: clock.call),
        ),
        readerPreferencesRepositoryProvider.overrideWithValue(
          preferencesRepository ??
              ReaderPreferencesRepository(database, clock: clock.call),
        ),
        readerDocumentControllerFactoryProvider.overrideWithValue(
          controllerFactory ?? (book, filePath) => fakeEpub,
        ),
        dictionaryServiceProvider.overrideWithValue(
          dictionaryServiceOverride ?? dictionaryService,
        ),
        readerSurfaceBuilderProvider.overrideWithValue(
          surfaceBuilder ??
              ({
                required context,
                required controller,
                required filePath,
                required initialPageNumber,
                required highlights,
                required onHighlightTap,
                required onCreateHighlight,
                required onBack,
              }) {
                return const FakeEpubSurface();
              },
        ),
      ],
      child: MaterialApp.router(
        theme: platform == null
            ? AppTheme.dark
            : AppTheme.dark.copyWith(platform: platform),
        routerConfig: router,
      ),
    );
  }

  Future<void> pumpReader(
    WidgetTester tester, {
    String bookId = 'book',
    Size size = const Size(800, 900),
    ReaderRepository? progressRepository,
    ReaderPreferencesRepository? preferencesRepository,
    ReaderDocumentController Function(BookDetails, String)? controllerFactory,
    ReaderSurfaceBuilder? surfaceBuilder,
    ReadingSessionTrackerFactory? sessionTrackerFactory,
    DictionaryService? dictionaryServiceOverride,
    TargetPlatform? platform,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      readerApp(
        bookId,
        progressRepository: progressRepository,
        preferencesRepository: preferencesRepository,
        controllerFactory: controllerFactory,
        surfaceBuilder: surfaceBuilder,
        sessionTrackerFactory: sessionTrackerFactory,
        dictionaryServiceOverride: dictionaryServiceOverride,
        platform: platform,
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    }
  }

  Future<void> tapOutsidePopup(WidgetTester tester) async {
    final rect = tester.getRect(
      find.byKey(const ValueKey('fake-epub-surface')),
    );
    await tester.tapAt(Offset(rect.left + 20, rect.center.dy));
    await tester.pumpAndSettle();
  }

  testWidgets('loads saved EPUB progress and restores after engine ready', (
    tester,
  ) async {
    await seedEpub();
    final saved = EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3);
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: saved,
      percent: 0.65,
    );
    final bridge = FakeEpubEngineBridge();
    final controller = EpubDocumentController(
      filePath: storage.resolve('books/book.epub').path,
      bridge: bridge,
    );
    addTearDown(controller.dispose);
    await pumpReader(
      tester,
      size: const Size(800, 900),
      controllerFactory: (book, filePath) => controller,
    );
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
    expect(controller.isReady, isFalse);
    expect(bridge.goToCalls, isEmpty);

    bridge.emitReady();
    await tester.pumpAndSettle();
    expect(controller.isReady, isTrue);
    expect(bridge.goToCalls, [saved.cfi]);
    expect(bridge.openBookCalls, [bridge.bookUri.toString()]);
  });

  testWidgets('starts an EPUB at the beginning without saved progress', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    expect(fakeEpub.restoreCalls, isEmpty);
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
    expect(find.text('5% read'), findsOneWidget);
  });

  testWidgets('ignores non-EPUB and corrupt saved locators for an EPUB', (
    tester,
  ) async {
    await seedEpub();
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: PdfLocator(page: 4, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.3,
    );
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    expect(fakeEpub.restoreCalls, isEmpty);
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);

    await database.customStatement(
      "UPDATE reading_progress SET locator = 'not json' WHERE book_id = 'book'",
    );
    fakeEpub.dispose();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    expect(fakeEpub.restoreCalls, isEmpty);
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
  });

  testWidgets('opening an EPUB marks it as reading', (tester) async {
    await seedEpub();
    await pumpReader(tester, size: const Size(800, 900));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    final details = await repository.getBook('book');
    expect(details!.status.wireValue, 'reading');
    expect(details.lastOpenedAt, isNotNull);
    expect(details.startedAt, isNotNull);
  });

  testWidgets('shows EPUB loading, ready surface and file-missing states', (
    tester,
  ) async {
    await seedEpub(writeFile: false);
    await pumpReader(tester);
    expect(find.text('The book file is missing.'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsNothing);

    fakeEpub.dispose();
    fakeEpub = FakeEpubDocumentController();
    await seedEpub(id: 'book2');
    fakeEpub.isReady = false;
    await pumpReader(tester, bookId: 'book2');
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('epub-next-page')))
          .onPressed,
      isNull,
    );
    fakeEpub.isReady = true;
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('epub-next-page')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('shows loading state while saved progress loads', (tester) async {
    await seedEpub();
    final delayed = DelayedEpubProgressRepository(database, clock: clock.call);
    delayed.gate = Completer<void>();
    await pumpReader(tester, progressRepository: delayed, settle: false);
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reader-progress-loading')),
      findsOneWidget,
    );
    delayed.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
  });

  testWidgets('starts tracking after saved EPUB progress loads', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    final delayed = DelayedEpubProgressRepository(database, clock: clock.call);
    delayed.gate = Completer<void>();
    final scheduler = FakeTimerScheduler();
    ReadingSessionTracker? tracker;
    await pumpReader(
      tester,
      progressRepository: delayed,
      sessionTrackerFactory: createTestSessionTrackerFactory(
        clock: clock.call,
        timerScheduler: scheduler,
        onCreated: (created) => tracker = created,
      ),
      settle: false,
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reader-progress-loading')),
      findsOneWidget,
    );
    expect(tracker, isNotNull);
    expect(tracker!.isStarted, isFalse);
    expect(scheduler.activeCount, 0);

    delayed.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
    expect(tracker!.isStarted, isTrue);
    expect(tracker!.isActive, isTrue);
    expect(scheduler.activeCount, 1);

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();
    expect(tracker!.isStopped, isTrue);
  });

  testWidgets('EPUB reader shows chapter, navigation and progress slider', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(
      isReady: true,
      canGoNext: true,
      canGoPrevious: false,
      currentChapterLabel: 'Chapter 4: The Orchard',
    );
    await pumpReader(tester);

    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
    expect(find.text('The Quiet Slope'), findsOneWidget);
    expect(find.text('Chapter 4: The Orchard'), findsOneWidget);
    expect(find.text('Page 1 / 12'), findsNothing);
    expect(find.byKey(const ValueKey('reader-page-label')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zoom-in')), findsNothing);
    expect(find.byKey(const ValueKey('reader-fit-fitWidth')), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);

    final previous = find.byKey(const ValueKey('epub-previous-page'));
    final next = find.byKey(const ValueKey('epub-next-page'));
    expect(tester.widget<IconButton>(previous).onPressed, isNull);
    expect(tester.widget<IconButton>(next).onPressed, isNotNull);

    await tester.tap(next);
    await tester.pump();
    expect(fakeEpub.nextPageCalls, 1);

    fakeEpub
      ..canGoNext = false
      ..canGoPrevious = true;
    await tester.pump();
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    expect(tester.widget<IconButton>(previous).onPressed, isNotNull);
    await tester.tap(previous);
    await tester.pump();
    expect(fakeEpub.previousPageCalls, 1);

    final sliderFinder = find.byKey(const ValueKey('epub-progress-slider'));
    final slider = tester.widget<Slider>(sliderFinder);
    slider.onChanged!(0.5);
    await tester.pump();
    expect(fakeEpub.goToFractionCalls, isEmpty);
    expect(find.text('5% read'), findsOneWidget);
    tester.widget<Slider>(sliderFinder).onChangeEnd!(0.5);
    await tester.pumpAndSettle();
    expect(fakeEpub.goToFractionCalls, [0.5]);

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.42,
    );
    await tester.pump();
    expect(find.text('42% read'), findsOneWidget);
  });

  testWidgets('EPUB controls show current page and total pages', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester);
    expect(find.byKey(const ValueKey('epub-page-label')), findsNothing);

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.25,
      page: 12,
      pageCount: 240,
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('epub-page-label')), findsOneWidget);
    expect(find.text('Page 12 / 240'), findsOneWidget);
    expect(find.text('25% read'), findsOneWidget);
  });

  testWidgets('persists the EPUB total page count on first reading', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester);

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.25,
      page: 12,
      pageCount: 240,
    );
    await tester.pumpAndSettle();

    expect((await repository.getBook('book'))!.pageCount, 240);

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/10!/4/2)', chapterIndex: 4),
      percent: 0.6,
      page: 144,
      pageCount: 999,
    );
    await tester.pumpAndSettle();
    expect((await repository.getBook('book'))!.pageCount, 240);
  });

  testWidgets('chapter label falls back to the book title or EPUB', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('epub-chapter-label')))
          .data,
      'The Quiet Slope',
    );

    fakeEpub = FakeEpubDocumentController(isReady: true);
    await seedEpub(id: 'untitled', title: '   ');
    await pumpReader(tester, bookId: 'untitled');
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('epub-chapter-label')))
          .data,
      'EPUB',
    );
  });

  testWidgets('EPUB Contents shows nested outline, jumps and empty state', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(
      isReady: true,
      outlineEntries: const [
        ReaderOutlineEntry(
          title: 'Part One',
          destination: 'text/chapter1.xhtml',
          children: [
            ReaderOutlineEntry(
              title: 'Chapter 1',
              destination: 'text/chapter1.xhtml',
            ),
          ],
        ),
      ],
    );
    await pumpReader(tester);
    await tester.tap(find.byKey(const ValueKey('reader-action-contents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('outline-entry-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline-entry-0.0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('outline-entry-0.0')));
    await tester.pumpAndSettle();
    expect(fakeEpub.jumpedOutline.single.title, 'Chapter 1');

    fakeEpub.dispose();
    fakeEpub = FakeEpubDocumentController(
      isReady: true,
      outlineEntries: const [],
    );
    await pumpReader(tester);
    await tester.tap(find.byKey(const ValueKey('reader-action-contents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('outline-empty')), findsOneWidget);
    expect(find.text('This book has no table of contents.'), findsOneWidget);
  });

  testWidgets(
    'EPUB controls overlay without restyling and hide automatically',
    (tester) async {
      await seedEpub();
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(
        tester,
        size: const Size(360, 800),
        platform: TargetPlatform.windows,
      );
      expect(fakeEpub.applyStyleCalls, isNotEmpty);
      expect(fakeEpub.applyStyleCalls.last.zen, isFalse);
      expect(find.byKey(const ValueKey('reader-action-zen')), findsNothing);
      expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
      final surface = find.byKey(const ValueKey('fake-epub-surface'));
      final before = tester.getRect(surface);
      final styleCalls = fakeEpub.applyStyleCalls.length;

      await tester.pump(const Duration(milliseconds: 3200));
      await tester.pump();
      expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
      expect(find.byKey(const ValueKey('epub-controls')), findsNothing);
      expect(tester.getRect(surface), before);
      expect(fakeEpub.applyStyleCalls.length, styleCalls);
    },
  );

  testWidgets('Windows EPUB pointer edge reveals overlaid controls', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, platform: TargetPlatform.windows);
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('epub-controls')), findsNothing);

    fakeEpub.emitPointerEdge('bottom');
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('epub-controls')), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byKey(const ValueKey('epub-controls')), findsOneWidget);

    fakeEpub.emitPointerEdge('none');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('epub-controls')), findsNothing);
  });

  testWidgets('finishing the last EPUB page marks the book as finished', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true, canGoNext: false);
    await pumpReader(tester);
    expect(
      (await repository.getBook('book'))!.status,
      isNot(ReadingStatus.finished),
    );

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 1.0,
    );
    await tester.pump();
    await tester.pump();

    final book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.finished);
    expect(book.finishedAt, isNotNull);
  });

  testWidgets('EPUB highlights panel shows the resolved chapter label', (
    tester,
  ) async {
    await seedEpub();
    const cfi = 'epubcfi(/6/8!/4/2/1:0)';
    final added = await readerRepository.addHighlights(
      bookId: 'book',
      drafts: [
        HighlightDraft(
          locator: EpubLocator(
            cfi: cfi,
            cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:8)',
            chapterIndex: 3,
          ),
          color: HighlightColor.yellow,
          text: 'Chapter quote',
        ),
      ],
    );
    fakeEpub = FakeEpubDocumentController(isReady: true);
    fakeEpub.chapterLabels[cfi] = 'Chapter III';
    await pumpReader(tester);

    await tester.tap(find.byKey(const ValueKey('reader-action-highlights')));
    await tester.pumpAndSettle();

    final location = tester.widget<Text>(
      find.byKey(ValueKey('highlight-location-${added.single.id}')),
    );
    expect(location.data, 'Chapter III');
  });

  testWidgets('Style panel is EPUB-only, applies changes and persists them', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    expect(find.byKey(const ValueKey('reader-action-style')), findsOneWidget);
    expect(fakeEpub.applyStyleCalls, isNotEmpty);
    expect(fakeEpub.applyStyleCalls.last.fontSize, 19);
    expect(fakeEpub.applyStyleCalls.last.themeName, 'night');

    await tester.tap(find.byKey(const ValueKey('reader-action-style')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('style-panel')), findsOneWidget);
    expect(find.text('19 px'), findsOneWidget);
    expect(find.text('1.85'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(
            find.byKey(const ValueKey('style-margin-standard')),
          )
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('style-theme-night')),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('style-theme-swatch-night')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('style-font-increase')));
    await tester.pumpAndSettle();
    expect(find.text('20 px'), findsOneWidget);
    expect(fakeEpub.applyStyleCalls.last.fontSize, 20);

    await tester.tap(find.byKey(const ValueKey('style-line-increase')));
    await tester.pumpAndSettle();
    expect(find.text('1.90'), findsOneWidget);
    expect(fakeEpub.applyStyleCalls.last.lineHeight, closeTo(1.90, 1e-9));

    await tester.tap(find.byKey(const ValueKey('style-margin-wide')));
    await tester.pumpAndSettle();
    expect(fakeEpub.applyStyleCalls.last.margin, ReaderMargin.wide);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('style-margin-wide')))
          .selected,
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('style-theme-sepia')));
    await tester.pumpAndSettle();
    expect(fakeEpub.applyStyleCalls.last.themeName, 'sepia');
    expect(fakeEpub.applyStyleCalls.last.background, '#F3E9D6');
    expect(fakeEpub.applyStyleCalls.last.text, '#2A2118');

    final saved = await ReaderPreferencesRepository(
      database,
      clock: clock.call,
    ).getOrDefault();
    expect(saved.fontSize, 20);
    expect(saved.lineHeight, closeTo(1.90, 1e-9));
    expect(saved.margin, ReaderMargin.wide);
    expect(saved.theme, ReaderTheme.sepia);

    fakeEpub.dispose();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(1400, 900));
    expect(fakeEpub.applyStyleCalls.last.fontSize, 20);
    expect(fakeEpub.applyStyleCalls.last.themeName, 'sepia');
    await tester.tap(find.byKey(const ValueKey('reader-action-style')));
    await tester.pumpAndSettle();
    expect(find.text('20 px'), findsOneWidget);
    expect(find.text('1.90'), findsOneWidget);
  });

  testWidgets('compact Style sheet updates values, margin and theme live', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(360, 800));
    await tester.tap(find.byKey(const ValueKey('reader-action-style')));
    await tester.pumpAndSettle();

    expect(find.text('19 px'), findsOneWidget);
    expect(find.text('1.85'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('style-font-increase')));
    await tester.pumpAndSettle();
    expect(find.text('20 px'), findsOneWidget);
    expect(fakeEpub.applyStyleCalls.last.fontSize, 20);

    await tester.tap(find.byKey(const ValueKey('style-line-increase')));
    await tester.pumpAndSettle();
    expect(find.text('1.90'), findsOneWidget);
    expect(fakeEpub.applyStyleCalls.last.lineHeight, closeTo(1.90, 1e-9));

    await tester.ensureVisible(find.byKey(const ValueKey('style-margin-wide')));
    await tester.tap(find.byKey(const ValueKey('style-margin-wide')));
    await tester.pumpAndSettle();
    expect(fakeEpub.applyStyleCalls.last.margin, ReaderMargin.wide);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('style-margin-wide')))
          .selected,
      isTrue,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('style-theme-sepia')));
    await tester.tap(find.byKey(const ValueKey('style-theme-sepia')));
    await tester.pumpAndSettle();
    expect(fakeEpub.applyStyleCalls.last.themeName, 'sepia');
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('style-theme-sepia')),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('style-theme-night')),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Style panel works at 360, 800 and 1400 pixels without overflow',
    (tester) async {
      await seedEpub();
      await pumpReader(tester, size: const Size(360, 800));
      await tester.tap(find.byKey(const ValueKey('reader-action-style')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('style-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(800, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader-action-style')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('style-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('style-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed preference save keeps the applied setting in memory', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    final failing = FailingPreferencesRepository(database, clock: clock.call);
    await pumpReader(
      tester,
      size: const Size(800, 900),
      preferencesRepository: failing,
    );
    await tester.tap(find.byKey(const ValueKey('reader-action-style')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('style-font-decrease')));
    await tester.pump();
    expect(find.text('18 px'), findsOneWidget);
    expect(fakeEpub.applyStyleCalls.last.fontSize, 18);
    await tester.pumpAndSettle();
    expect(
      find.text('Reading preferences could not be saved.'),
      findsOneWidget,
    );
    final stored = await ReaderPreferencesRepository(
      database,
      clock: clock.call,
    ).getOrDefault();
    expect(stored.fontSize, 19);
  });

  testWidgets('EPUB search panel shows progress, results, errors and clears', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    final session = FakeEpubSearchSession();
    fakeEpub.searchSession = session;
    await pumpReader(tester, size: const Size(800, 900));
    await tester.tap(find.byKey(const ValueKey('reader-action-search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'lantern',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(session.startCalls, isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
    expect(session.startCalls, ['lantern']);

    session
      ..isSearching = true
      ..progress = null
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Searching…'), findsOneWidget);
    expect(find.textContaining('page '), findsNothing);

    session
      ..progress = 0.5
      ..matchCount = 5
      ..currentIndex = 1
      ..isComplete = true
      ..isSearching = false
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('2 / 5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-next')));
    await tester.pumpAndSettle();
    expect(session.nextCalls, 1);
    await tester.tap(find.byKey(const ValueKey('search-previous')));
    await tester.pumpAndSettle();
    expect(session.previousCalls, 1);

    session
      ..matchCount = 0
      ..currentIndex = null
      ..hasUnavailableText = true
      ..isComplete = true
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-unavailable')), findsOneWidget);
    expect(find.text('This book has no searchable text.'), findsOneWidget);

    session
      ..hasUnavailableText = false
      ..hasPartialText = true
      ..matchCount = 2
      ..currentIndex = 0
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-partial')), findsOneWidget);

    session
      ..hasPartialText = false
      ..error = StateError('boom')
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-error')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-clear')));
    await tester.pumpAndSettle();
    expect(session.clearCalls, greaterThanOrEqualTo(1));
    expect(find.byKey(const ValueKey('search-next')), findsNothing);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-field')),
    );
    expect(field.controller!.text, isEmpty);

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(session.disposed, isTrue);
  });

  testWidgets('EPUB bookmarks add a CFI, label, jump and delete with confirm', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(
      isReady: true,
      currentChapterLabel: 'II',
    );
    await pumpReader(tester, size: const Size(800, 900));
    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.65,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reader-action-bookmarks')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmarks-empty')), findsOneWidget);
    expect(find.textContaining('current position'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bookmark-add')));
    await tester.pumpAndSettle();
    final rows = await database.select(database.bookmarkEntries).get();
    expect(rows, hasLength(1));
    final bookmark = rows.single;
    final locator = ReadingLocator.decode(bookmark.locator) as EpubLocator;
    expect(locator.cfi, 'epubcfi(/6/8!/4/2)');
    expect(locator.chapterIndex, 3);
    expect(locator.cfiRange, isNull);
    expect(locator.scrollOffset, 0);
    expect(bookmark.sortIndex, 3);
    expect(bookmark.label, 'II');
    expect(find.text('II'), findsWidgets);
    expect(find.textContaining('Chapter 4'), findsNothing);
    expect(find.text('Bookmarks 1'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('bookmark-edit-${bookmark.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bookmark-label-field')),
      'Start here',
    );
    await tester.tap(find.byKey(const ValueKey('bookmark-label-save')));
    await tester.pumpAndSettle();
    final labeled =
        (await database.select(database.bookmarkEntries).get()).single;
    expect(labeled.label, 'Start here');
    expect(labeled.createdAt, bookmark.createdAt);
    expect(ReadingLocator.decode(labeled.locator), locator);
    expect(find.text('Start here'), findsOneWidget);
    expect(find.textContaining('Chapter 4'), findsNothing);

    fakeEpub.emitPosition(
      locator: EpubLocator(cfi: 'epubcfi(/6/10!/4/2)', chapterIndex: 4),
      percent: 0.8,
    );
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('bookmark-jump-${bookmark.id}')));
    await tester.pumpAndSettle();
    expect(fakeEpub.restoreCalls, contains(locator));

    await tester.tap(find.byKey(ValueKey('bookmark-delete-${bookmark.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('bookmark-item-${bookmark.id}')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ValueKey('bookmark-delete-${bookmark.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bookmark-delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('bookmark-item-${bookmark.id}')), findsNothing);
    expect(find.byKey(const ValueKey('bookmarks-empty')), findsOneWidget);
    final deleted =
        (await database.select(database.bookmarkEntries).get()).single;
    expect(deleted.deletedAt, isNotNull);
  });

  testWidgets('EPUB bookmark panel closes on compact jump and fits widths', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    final created = await readerRepository.addBookmark(
      bookId: 'book',
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
    );
    await pumpReader(tester, size: const Size(360, 800));
    await tester.tap(find.byKey(const ValueKey('reader-action-bookmarks')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsOneWidget);
    expect(find.textContaining('Chapter 4'), findsWidgets);
    await tester.tap(find.byKey(ValueKey('bookmark-jump-${created.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    expect(fakeEpub.restoreCalls, contains(created.locator));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-action-bookmarks')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('EPUB reader fits at 360, 800 and 1400 logical pixels', (
    tester,
  ) async {
    await seedEpub(title: 'A very long EPUB title that truncates cleanly');
    await pumpReader(tester, size: const Size(360, 800));
    expect(find.byKey(const ValueKey('epub-controls')), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  EpubLocator epubLocator({
    String cfi = 'epubcfi(/6/8!/4/2/1:0)',
    String? cfiRange = 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
    int chapterIndex = 3,
  }) {
    return EpubLocator(
      cfi: cfi,
      cfiRange: cfiRange,
      chapterIndex: chapterIndex,
    );
  }

  ReaderSelection epubSelection({
    required String text,
    String cfi = 'epubcfi(/6/8!/4/2/1:0)',
    String? cfiRange = 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
    int chapterIndex = 3,
  }) {
    return ReaderSelection([
      ReaderSelectionRange(
        locator: epubLocator(
          cfi: cfi,
          cfiRange: cfiRange,
          chapterIndex: chapterIndex,
        ),
        text: text,
      ),
    ]);
  }

  testWidgets('selection popup saves a highlight in each color immediately', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    expect(fakeEpub.setHighlightsCalls, isNotEmpty);
    expect(fakeEpub.setHighlightsCalls.last, isEmpty);

    for (var index = 0; index < HighlightColor.values.length; index++) {
      final color = HighlightColor.values[index];
      final text = 'Quote number $index';
      final cfi = 'epubcfi(/6/${8 + index * 2}!/4/2/1:0)';
      final cfiRange =
          'epubcfi(/6/${8 + index * 2}!/4/2,/1:0,/1:${text.length})';
      fakeEpub.emitSelection(
        epubSelection(text: text, cfi: cfi, cfiRange: cfiRange),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('${text.length} characters selected'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reader-copy-selection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reader-dictionary-selection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reader-clear-selection')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('reader-highlight-${color.wireValue}')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);

      await tester.tap(
        find.byKey(ValueKey('reader-highlight-${color.wireValue}')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsNothing,
      );
      expect(fakeEpub.clearSelectionCalls, index + 1);

      final rows = await database.select(database.highlightEntries).get();
      expect(rows, hasLength(index + 1));
      final row = rows.last;
      expect(row.color, color);
      expect(row.note, isNull);
      expect(row.textContent, text);
      final locator = ReadingLocator.decode(row.locator) as EpubLocator;
      expect(locator.cfi, cfi);
      expect(locator.cfiRange, cfiRange);
      expect(locator.chapterIndex, 3);
      expect(locator.scrollOffset, 0);

      final synced = fakeEpub.setHighlightsCalls.last;
      expect(synced, hasLength(index + 1));
      expect(synced.last.color, color);
      expect(synced.last.text, text);
      expect(synced.last.locator, locator);
    }
    expect(
      fakeEpub.setHighlightsCalls.last.map((highlight) => highlight.color),
      HighlightColor.values,
    );
  });

  testWidgets('clearing an EPUB selection closes the selection popup', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester);
    fakeEpub.emitSelection(epubSelection(text: 'Cancel this'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);

    await tapOutsidePopup(tester);

    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
    expect(fakeEpub.clearSelectionCalls, 1);
    expect(await database.select(database.highlightEntries).get(), isEmpty);
    expect(fakeEpub.setHighlightsCalls.last, isEmpty);
  });

  testWidgets('failed EPUB highlight write keeps the selection and engine', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    final failing = FailingHighlightRepository(database, clock: clock.call);
    await pumpReader(
      tester,
      progressRepository: failing,
      controllerFactory: (book, filePath) => fakeEpub,
    );
    fakeEpub.emitSelection(epubSelection(text: 'Keep me'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-highlight-yellow')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
    expect(find.text('The highlight could not be saved.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(fakeEpub.clearSelectionCalls, 0);
    expect(await database.select(database.highlightEntries).get(), isEmpty);
    expect(fakeEpub.setHighlightsCalls.last, isEmpty);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapOutsidePopup(tester);
    expect(fakeEpub.clearSelectionCalls, 1);
    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
  });

  testWidgets('EPUB dictionary lookup uses the book language hint', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true, bookLanguage: 'es');
    dictionaryService.result = const DictionaryLookupResult(
      term: 'hola',
      status: DictionaryLookupStatus.found,
      languageName: 'Spanish',
      entries: [
        DictionaryEntry(
          partOfSpeech: 'Interjection',
          definitions: ['hello, hi'],
        ),
      ],
    );
    await pumpReader(tester);
    fakeEpub.emitSelection(epubSelection(text: 'hola'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reader-dictionary-selection')));
    await tester.pumpAndSettle();

    expect(dictionaryService.calls, [('hola', 'es')]);
    expect(find.byKey(const ValueKey('dictionary-result')), findsOneWidget);
    expect(find.text('SPANISH'), findsOneWidget);
    expect(find.text('hello, hi'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
  });

  testWidgets('custom selection handles extend the EPUB range', (tester) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(800, 900));
    fakeEpub.emitSelection(
      ReaderSelection(
        [ReaderSelectionRange(locator: epubLocator(), text: 'Quote')],
        layout: const ReaderSelectionLayout(
          boxes: [
            ReaderSelectionRect(left: 10, top: 20, width: 100, height: 30),
          ],
          start: ReaderSelectionPoint(x: 10, y: 50),
          end: ReaderSelectionPoint(x: 110, y: 50),
          viewportWidth: 400,
          viewportHeight: 800,
          customSelection: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('epub-selection-overlay')),
      findsOneWidget,
    );
    final overlayRect = tester.getRect(
      find.byKey(const ValueKey('epub-selection-overlay')),
    );
    final scaleX = overlayRect.width / 400;

    await tester.drag(
      find.byKey(const ValueKey('epub-selection-handle-end')),
      const Offset(40, 0),
    );
    await tester.pumpAndSettle();

    expect(fakeEpub.adjustSelectionCalls, isNotEmpty);
    final last = fakeEpub.adjustSelectionCalls.last;
    expect(last.$1, 'end');
    expect(last.$2, closeTo(110 + 40 / scaleX, 1));
    expect(last.$3, closeTo(50, 1));
  });

  testWidgets(
    'selection popup hides while dragging a handle and returns after',
    (tester) async {
      await seedEpub();
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester, size: const Size(800, 900));
      fakeEpub.emitSelection(
        ReaderSelection(
          [ReaderSelectionRange(locator: epubLocator(), text: 'Quote')],
          layout: const ReaderSelectionLayout(
            boxes: [
              ReaderSelectionRect(left: 10, top: 20, width: 100, height: 30),
            ],
            start: ReaderSelectionPoint(x: 10, y: 50),
            end: ReaderSelectionPoint(x: 110, y: 50),
            viewportWidth: 400,
            viewportHeight: 800,
            customSelection: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsOneWidget,
      );

      final handle = find.byKey(const ValueKey('epub-selection-handle-end'));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('epub-selection-overlay')),
        findsOneWidget,
      );
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(fakeEpub.adjustSelectionCalls, isNotEmpty);
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsOneWidget,
      );
    },
  );

  testWidgets('selection popup is compact and anchored near the selection', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester, size: const Size(1000, 900));
    fakeEpub.emitSelection(
      ReaderSelection(
        [ReaderSelectionRange(locator: epubLocator(), text: 'Anchored quote')],
        layout: const ReaderSelectionLayout(
          boxes: [
            ReaderSelectionRect(left: 100, top: 80, width: 120, height: 24),
          ],
          start: ReaderSelectionPoint(x: 100, y: 104),
          end: ReaderSelectionPoint(x: 220, y: 104),
          viewportWidth: 800,
          viewportHeight: 600,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final surfaceRect = tester.getRect(
      find.byKey(const ValueKey('fake-epub-surface')),
    );
    final popupRect = tester.getRect(
      find.byKey(const ValueKey('reader-selection-popup')),
    );
    final scaleX = surfaceRect.width / 800;
    final scaleY = surfaceRect.height / 600;
    final selectionRect = Rect.fromLTWH(
      surfaceRect.left + 100 * scaleX,
      surfaceRect.top + 80 * scaleY,
      120 * scaleX,
      24 * scaleY,
    );
    expect(popupRect.width, lessThanOrEqualTo(340));
    expect(popupRect.width, lessThan(surfaceRect.width / 2));
    expect(popupRect.center.dx, closeTo(surfaceRect.left + 220 * scaleX, 90));
    final horizontallyNear =
        popupRect.left < selectionRect.right + 40 &&
        popupRect.right > selectionRect.left - 40;
    expect(horizontallyNear, isTrue);
    final above = selectionRect.top - popupRect.bottom;
    final below = popupRect.top - selectionRect.bottom;
    expect(
      (above >= -1 && above <= 80) || (below >= -1 && below <= 90),
      isTrue,
      reason: 'popup should sit just above or below the selection',
    );
    expect(
      find.byKey(const ValueKey('reader-selection-note-field')),
      findsOneWidget,
    );
  });

  testWidgets(
    'tapping an EPUB highlight opens the editor and updates color and note',
    (tester) async {
      await seedEpub();
      final locator = epubLocator();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: locator,
            color: HighlightColor.yellow,
            text: 'Tap me',
            note: 'Old note',
          ),
        ],
      );
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester);
      expect(fakeEpub.setHighlightsCalls.last, hasLength(1));
      expect(fakeEpub.setHighlightsCalls.last.single.id, added.single.id);
      expect(
        fakeEpub.setHighlightsCalls.last.single.color,
        HighlightColor.yellow,
      );

      fakeEpub.emitHighlightTap(added.single);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsOneWidget);
      expect(find.text('Edit highlight'), findsOneWidget);
      expect(find.text('Tap me'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('highlight-note-field')),
            )
            .controller!
            .text,
        'Old note',
      );

      await tester.tap(find.byKey(const ValueKey('highlight-color-pink')));
      await tester.enterText(
        find.byKey(const ValueKey('highlight-note-field')),
        'New note',
      );
      await tester.tap(find.byKey(const ValueKey('highlight-sheet-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
      final row =
          (await database.select(database.highlightEntries).get()).single;
      expect(row.color, HighlightColor.pink);
      expect(row.note, 'New note');
      expect(row.textContent, 'Tap me');
      expect(ReadingLocator.decode(row.locator), locator);
      expect(fakeEpub.setHighlightsCalls.last.single.id, added.single.id);
      expect(
        fakeEpub.setHighlightsCalls.last.single.color,
        HighlightColor.pink,
      );
    },
  );

  testWidgets(
    'EPUB highlights panel shows chapters, edits and deletes with confirmation',
    (tester) async {
      await seedEpub();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: epubLocator(chapterIndex: 3),
            color: HighlightColor.blue,
            text: 'Chapter quote',
            note: 'Panel note',
          ),
        ],
      );
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('reader-action-highlights')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlights-empty')), findsNothing);
      expect(find.text('Chapter 4'), findsOneWidget);
      final mark = tester.widget<Container>(
        find.byKey(ValueKey('highlight-color-mark-${added.single.id}')),
      );
      final decoration = mark.decoration! as BoxDecoration;
      expect(decoration.color, highlightColorFor(HighlightColor.blue));

      await tester.tap(
        find.byKey(ValueKey('highlight-delete-${added.single.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('highlight-item-${added.single.id}')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(ValueKey('highlight-delete-${added.single.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('highlight-delete-confirm')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('highlight-item-${added.single.id}')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('highlights-empty')), findsOneWidget);
      expect(
        find.text(
          'No highlights yet. Select text in the book and choose a color to save one.',
        ),
        findsOneWidget,
      );
      final deleted =
          (await database.select(database.highlightEntries).get()).single;
      expect(deleted.deletedAt, isNotNull);
      expect(fakeEpub.setHighlightsCalls.last, isEmpty);
    },
  );

  testWidgets(
    'EPUB highlight sheet delete confirms and removes the engine annotation',
    (tester) async {
      await seedEpub();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: epubLocator(),
            color: HighlightColor.green,
            text: 'Remove me',
          ),
        ],
      );
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester);
      fakeEpub.emitHighlightTap(added.single);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('highlight-sheet-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Delete this highlight?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsOneWidget);
      expect(
        (await database.select(database.highlightEntries).get())
            .single
            .deletedAt,
        isNull,
      );

      await tester.tap(find.byKey(const ValueKey('highlight-sheet-delete')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('highlight-sheet-delete-confirm')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
      expect(
        (await database.select(database.highlightEntries).get())
            .single
            .deletedAt,
        isNotNull,
      );
      expect(fakeEpub.setHighlightsCalls.last, isEmpty);
    },
  );

  testWidgets('EPUB highlights panel empty state and missing selection state', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    await pumpReader(tester);
    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reader-action-highlights')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('highlights-empty')), findsOneWidget);
    expect(
      find.text(
        'No highlights yet. Select text in the book and choose a color to save one.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('PDF'), findsNothing);
  });

  testWidgets(
    'invalid EPUB selection and rejected selection report book wording',
    (tester) async {
      await seedEpub();
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester);
      fakeEpub.emitSelection(epubSelection(text: 'No range', cfiRange: null));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader-highlight-yellow')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsOneWidget,
      );
      expect(
        find.text('Select text within one chapter to highlight it.'),
        findsOneWidget,
      );
      expect(await database.select(database.highlightEntries).get(), isEmpty);

      fakeEpub.emitSelectionRejected(
        'Select text within one chapter to highlight it.',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Select text within one chapter to highlight it.'),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'EPUB selection popup, sheet and panel fit at 360, 800 and 1400 pixels',
    (tester) async {
      await seedEpub();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: epubLocator(),
            color: HighlightColor.pink,
            text:
                'A long EPUB highlight that should wrap or truncate cleanly in '
                'the sheet and panel at every supported width.',
            note: 'A long note that also wraps without overflowing the panel.',
          ),
        ],
      );
      fakeEpub = FakeEpubDocumentController(isReady: true);
      await pumpReader(tester, size: const Size(360, 800));
      fakeEpub.emitSelection(epubSelection(text: 'Narrow selection'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tapOutsidePopup(tester);
      expect(
        find.byKey(const ValueKey('reader-selection-popup')),
        findsNothing,
      );

      fakeEpub.emitHighlightTap(added.single);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('highlight-sheet-cancel')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('reader-action-highlights')));
      await tester.pumpAndSettle();
      expect(find.text('Chapter 4'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(800, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader-action-highlights')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('highlight-item-${added.single.id}')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(ValueKey('highlight-item-${added.single.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets('opening a wide panel keeps the EPUB surface mounted', (
    tester,
  ) async {
    await seedEpub();
    fakeEpub = FakeEpubDocumentController(isReady: true);
    var mounts = 0;
    var disposes = 0;
    await pumpReader(
      tester,
      size: const Size(800, 900),
      surfaceBuilder:
          ({
            required context,
            required controller,
            required filePath,
            required initialPageNumber,
            required highlights,
            required onHighlightTap,
            required onCreateHighlight,
            required onBack,
          }) {
            return _MountCountingSurface(
              onMount: () => mounts++,
              onDispose: () => disposes++,
            );
          },
    );
    expect(mounts, 1);
    expect(disposes, 0);

    await tester.tap(find.byKey(const ValueKey('reader-action-contents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-side')), findsOneWidget);
    expect(mounts, 1);
    expect(disposes, 0);

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-side')), findsNothing);
    expect(mounts, 1);
    expect(disposes, 0);
  });

  testWidgets('EPUB route no longer shows the old stage message', (
    tester,
  ) async {
    await seedEpub();
    await pumpReader(tester);
    expect(find.textContaining('arrives in stage 400'), findsNothing);
    expect(find.byKey(const ValueKey('fake-epub-surface')), findsOneWidget);
  });
}

class DelayedEpubProgressRepository extends ReaderRepository {
  DelayedEpubProgressRepository(super.db, {super.clock});

  Completer<void>? gate;

  @override
  Future<ReadingProgress?> getProgress(String bookId) async {
    final pending = gate;
    if (pending != null) await pending.future;
    return super.getProgress(bookId);
  }
}

class FailingPreferencesRepository extends ReaderPreferencesRepository {
  FailingPreferencesRepository(super.db, {super.clock});

  @override
  Future<void> save(ReaderPreferences preferences) async {
    throw StateError('save failed');
  }
}

class FailingHighlightRepository extends ReaderRepository {
  FailingHighlightRepository(super.db, {super.clock});

  @override
  Future<List<Highlight>> addHighlights({
    required String bookId,
    required List<HighlightDraft> drafts,
  }) async {
    throw StateError('write failed');
  }
}

class _MountCountingSurface extends StatefulWidget {
  const _MountCountingSurface({required this.onMount, required this.onDispose});

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_MountCountingSurface> createState() => _MountCountingSurfaceState();
}

class _MountCountingSurfaceState extends State<_MountCountingSurface> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: Colors.black);
  }
}
