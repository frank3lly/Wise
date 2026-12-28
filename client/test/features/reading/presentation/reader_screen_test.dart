import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/app/app.dart';
import 'package:wise/app/splash_screen.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/library/presentation/widgets/library_book_card.dart';
import 'package:wise/features/reading/application/reading_session_tracker.dart';
import 'package:wise/features/reading/data/pdf_reader_document_controller.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/domain/reading_progress.dart';
import 'package:wise/features/reading/domain/reading_session.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';

import '../../../helpers/fake_reader.dart';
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
  late FakeReaderDocumentController fake;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_reader_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    readerRepository = ReaderRepository(database, clock: clock.call);
    fake = FakeReaderDocumentController();
  });

  tearDown(() async {
    if (!fake.disposed) fake.dispose();
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<void> seedBook({
    required String id,
    String title = 'The Quiet Slope',
    BookFormat format = BookFormat.pdf,
    bool writeFile = true,
  }) async {
    final relativePath = 'books/$id.${format.extension}';
    await repository.insertImportedBook(
      id: id,
      title: title,
      authors: const ['Ada Lovelace'],
      format: format,
      fileHash: id.padRight(64, '0').substring(0, 64),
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
    ValueChanged<int>? onInitialPage,
    ReadingSessionTrackerFactory? sessionTrackerFactory,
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
        readerDocumentControllerFactoryProvider.overrideWithValue(
          (book, filePath) => fake,
        ),
        readerSurfaceBuilderProvider.overrideWithValue(({
          required context,
          required controller,
          required filePath,
          required initialPageNumber,
          required highlights,
          required onHighlightTap,
          required onCreateHighlight,
          required onBack,
        }) {
          onInitialPage?.call(initialPageNumber);
          return const FakeReaderSurface();
        }),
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
    ValueChanged<int>? onInitialPage,
    ReadingSessionTrackerFactory? sessionTrackerFactory,
    TargetPlatform? platform,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      readerApp(
        bookId,
        progressRepository: progressRepository,
        onInitialPage: onInitialPage,
        sessionTrackerFactory: sessionTrackerFactory,
        platform: platform,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the loading state while details load', (tester) async {
    await seedBook(id: 'book');
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(readerApp('book'));
    expect(find.byKey(const ValueKey('reader-loading')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
  });

  testWidgets('shows loading while saved progress loads and restores it', (
    tester,
  ) async {
    await seedBook(id: 'book');
    final savedLocator = PdfLocator(
      page: 5,
      offsetX: 0.2,
      offsetY: 0.3,
      zoom: 1.5,
    );
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: savedLocator,
      percent: 5 / 12,
    );
    final delayed = DelayedReaderRepository(database, clock: clock.call);
    delayed.gate = Completer<void>();
    int? initialPage;

    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      readerApp(
        'book',
        progressRepository: delayed,
        onInitialPage: (page) => initialPage = page,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reader-progress-loading')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsNothing);

    delayed.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(initialPage, 5);
    expect(fake.restoreCalls.single, savedLocator);
    expect(find.text('Page 5 / 12'), findsOneWidget);
  });

  testWidgets('starts at page 1 when there is no saved progress', (
    tester,
  ) async {
    await seedBook(id: 'book');
    int? initialPage;
    await pumpReader(tester, onInitialPage: (page) => initialPage = page);

    expect(initialPage, 1);
    expect(fake.restoreCalls, isEmpty);
    expect(find.text('Page 1 / 12'), findsOneWidget);
  });

  testWidgets('opening a PDF marks it as reading', (tester) async {
    await seedBook(id: 'book');
    await pumpReader(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.reading);
    expect(book.lastOpenedAt, isNotNull);
    expect(book.startedAt, isNotNull);
  });

  testWidgets('flushes pending progress before the back action leaves', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    fake.emitPosition(PdfLocator(page: 4, offsetX: 0.1, offsetY: 0.2, zoom: 1));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();

    expect(find.text('Library route'), findsOneWidget);
    final progress = await readerRepository.getProgress('book');
    expect((progress!.locator as PdfLocator).page, 4);
  });

  testWidgets('finishing the last PDF page marks the book as finished', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester);
    expect((await repository.getBook('book'))!.status, ReadingStatus.reading);

    fake.emitPosition(PdfLocator(page: 12, offsetX: 0, offsetY: 0, zoom: 1));
    await tester.pump();
    await tester.pump();

    final book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.finished);
    expect(book.finishedAt, isNotNull);
  });

  testWidgets('shows a not-found state for a missing book', (tester) async {
    await pumpReader(tester, bookId: 'missing');

    expect(find.text('This book is not in the library.'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsNothing);
  });

  testWidgets('opens the shared reader route for an EPUB book', (tester) async {
    await seedBook(id: 'epub', format: BookFormat.epub);
    await pumpReader(tester, bookId: 'epub');

    expect(find.textContaining('arrives in stage 400'), findsNothing);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
  });

  testWidgets('shows a file-missing state when the stored file is absent', (
    tester,
  ) async {
    await seedBook(id: 'book', writeFile: false);
    await pumpReader(tester);

    expect(find.text('The book file is missing.'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsNothing);
  });

  testWidgets('opens a PDF reader with title and page controls', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(find.text('The Quiet Slope'), findsOneWidget);
    expect(find.text('Page 1 / 12'), findsOneWidget);
    expect(find.text('8% read'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-action-style')), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves between pages and disables the boundaries', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    final previous = find.byKey(const ValueKey('reader-previous-page'));
    final next = find.byKey(const ValueKey('reader-next-page'));
    expect(tester.widget<IconButton>(previous).onPressed, isNull);
    expect(tester.widget<IconButton>(next).onPressed, isNotNull);

    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2]);
    expect(find.text('Page 2 / 12'), findsOneWidget);

    fake.emitPosition(PdfLocator(page: 12, offsetX: 0, offsetY: 0, zoom: 1));
    await tester.pumpAndSettle();
    expect(find.text('Page 12 / 12'), findsOneWidget);
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    expect(tester.widget<IconButton>(previous).onPressed, isNotNull);

    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 11]);
  });

  testWidgets('validates and applies the page jump dialog', (tester) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    await tester.tap(find.byKey(const ValueKey('reader-page-label')));
    await tester.pumpAndSettle();
    expect(find.text('Jump to page'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('reader-jump-field')),
      'abc',
    );
    await tester.tap(find.byKey(const ValueKey('reader-jump-go')));
    await tester.pump();
    expect(find.text('Enter a page number.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('reader-jump-field')),
      '99',
    );
    await tester.tap(find.byKey(const ValueKey('reader-jump-go')));
    await tester.pump();
    expect(find.text('Enter a page from 1 to 12.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('reader-jump-field')),
      '5',
    );
    await tester.tap(find.byKey(const ValueKey('reader-jump-go')));
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [5]);
    expect(find.text('Page 5 / 12'), findsOneWidget);
  });

  testWidgets('page slider only commits on drag end', (tester) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    final sliderFinder = find.byKey(const ValueKey('reader-page-slider'));
    final slider = tester.widget<Slider>(sliderFinder);
    slider.onChanged!(9);
    await tester.pump();
    expect(fake.goToPageCalls, isEmpty);

    tester.widget<Slider>(sliderFinder).onChangeEnd!(7);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [7]);
    expect(find.text('Page 7 / 12'), findsOneWidget);
  });

  testWidgets('wide layout shows zoom and fit controls inline', (tester) async {
    await seedBook(id: 'book');
    await pumpReader(tester, size: const Size(800, 900));

    expect(find.byKey(const ValueKey('reader-view-menu')), findsNothing);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-zoom-in')));
    await tester.pumpAndSettle();
    expect(fake.zoomInCalls, 1);
    expect(find.text('125%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-zoom-out')));
    await tester.pumpAndSettle();
    expect(fake.zoomOutCalls, 1);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-fit-fitPage')));
    await tester.pumpAndSettle();
    expect(fake.fitMode, PdfReaderFitMode.fitPage);
    expect(fake.fitModeCalls, [PdfReaderFitMode.fitPage]);

    await tester.tap(find.byKey(const ValueKey('reader-fit-actualSize')));
    await tester.pumpAndSettle();
    expect(fake.fitMode, PdfReaderFitMode.actualSize);
  });

  testWidgets('compact layout puts zoom and fit in the View menu', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester, size: const Size(360, 800));

    expect(find.byKey(const ValueKey('reader-zoom-in')), findsNothing);
    expect(find.byKey(const ValueKey('reader-view-menu')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fit page'));
    await tester.pumpAndSettle();
    expect(fake.fitMode, PdfReaderFitMode.fitPage);
    expect(fake.fitModeCalls, [PdfReaderFitMode.fitPage]);

    await tester.tap(find.byKey(const ValueKey('reader-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zoom in'));
    await tester.pumpAndSettle();
    expect(fake.zoomInCalls, 1);
  });

  testWidgets('hides page controls for a one-page document', (tester) async {
    fake.dispose();
    fake = FakeReaderDocumentController(pageCount: 1);
    await seedBook(id: 'book');
    await pumpReader(tester);

    expect(find.byKey(const ValueKey('reader-page-slider')), findsNothing);
    expect(find.byKey(const ValueKey('reader-previous-page')), findsNothing);
    expect(find.byKey(const ValueKey('reader-next-page')), findsNothing);
    expect(find.byKey(const ValueKey('reader-page-label')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reader layouts do not overflow at 360, 800 and 1400 widths', (
    tester,
  ) async {
    await seedBook(
      id: 'book',
      title: 'A very long book title that must truncate instead of overflowing',
    );
    await pumpReader(tester, size: const Size(360, 800));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Book details Read opens the reader outside the shell', (
    tester,
  ) async {
    await seedBook(id: 'book');
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
        splashMinDurationProvider.overrideWithValue(Duration.zero),
          bookRepositoryProvider.overrideWithValue(repository),
          bookStorageProvider.overrideWith((ref) => storage),
          readerRepositoryProvider.overrideWithValue(readerRepository),
          readingSessionTrackerFactoryProvider.overrideWithValue(
            createTestSessionTrackerFactory(clock: clock.call),
          ),
          readerDocumentControllerFactoryProvider.overrideWithValue(
            (book, filePath) => fake,
          ),
          readerSurfaceBuilderProvider.overrideWithValue(
            ({
              required context,
              required controller,
              required filePath,
              required initialPageNumber,
              required highlights,
              required onHighlightTap,
              required onCreateHighlight,
              required onBack,
            }) => const FakeReaderSurface(),
          ),
        ],
        child: const WiseApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(LibraryBookRow).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-book')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('read-book')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-book')), findsOneWidget);
    expect(fake.disposed, isTrue);
  });

  testWidgets('starts tracking after saved progress loads', (tester) async {
    await seedBook(id: 'book');
    final delayed = DelayedReaderRepository(database, clock: clock.call);
    delayed.gate = Completer<void>();
    final scheduler = FakeTimerScheduler();
    ReadingSessionTracker? tracker;

    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      readerApp(
        'book',
        progressRepository: delayed,
        sessionTrackerFactory: createTestSessionTrackerFactory(
          clock: clock.call,
          timerScheduler: scheduler,
          onCreated: (created) => tracker = created,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reader-progress-loading')),
      findsOneWidget,
    );
    expect(tracker, isNotNull);
    expect(tracker!.isStarted, isFalse);
    expect(tracker!.isActive, isFalse);
    expect(scheduler.activeCount, 0);

    delayed.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(tracker!.isStarted, isTrue);
    expect(tracker!.isActive, isTrue);
    expect(scheduler.activeCount, 1);

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();
    expect(tracker!.isStopped, isTrue);
  });

  testWidgets('pointer, keyboard, position and selection call activity', (
    tester,
  ) async {
    await seedBook(id: 'book');
    final scheduler = FakeTimerScheduler();
    ReadingSessionTracker? tracker;
    await pumpReader(
      tester,
      sessionTrackerFactory: createTestSessionTrackerFactory(
        clock: clock.call,
        timerScheduler: scheduler,
        onCreated: (created) => tracker = created,
      ),
    );
    expect(tracker!.isActive, isTrue);
    expect(scheduler.timers, hasLength(1));

    final surfaceRect = tester.getRect(
      find.byKey(const ValueKey('fake-reader-surface')),
    );
    await tester.tapAt(Offset(surfaceRect.center.dx, surfaceRect.top + 100));
    await tester.pump();
    expect(scheduler.timers, hasLength(2));
    expect(scheduler.activeCount, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(scheduler.timers, hasLength(3));
    expect(scheduler.activeCount, 1);

    fake.emitPosition(PdfLocator(page: 2, offsetX: 0.1, offsetY: 0.2, zoom: 1));
    await tester.pump();
    expect(scheduler.timers, hasLength(4));
    expect(scheduler.activeCount, 1);

    fake.emitSelection(
      ReaderSelection([
        ReaderSelectionRange(
          locator: PdfLocator(page: 2, offsetX: 0.1, offsetY: 0.2, zoom: 1),
          text: 'selected text',
        ),
      ]),
    );
    await tester.pump();
    expect(scheduler.timers, hasLength(5));
    expect(scheduler.activeCount, 1);
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();
  });

  testWidgets('back awaits session stop and does not duplicate on dispose', (
    tester,
  ) async {
    await seedBook(id: 'book');
    final sessionRepository = GatedReadingSessionRepository(
      database,
      clock: clock.call,
    );
    final gate = Completer<void>();
    sessionRepository.saveGate = gate;
    final scheduler = FakeTimerScheduler();
    ReadingSessionTracker? tracker;

    await pumpReader(
      tester,
      sessionTrackerFactory: createTestSessionTrackerFactory(
        clock: clock.call,
        repository: sessionRepository,
        timerScheduler: scheduler,
        onCreated: (created) => tracker = created,
      ),
    );
    expect(tracker!.isActive, isTrue);
    clock.advance(const Duration(seconds: 45));

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pump();
    expect(find.text('Library route'), findsNothing);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(sessionRepository.calls, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Library route'), findsOneWidget);

    final rows = await sessionRepository.getSessions(bookId: 'book');
    expect(rows, hasLength(1));
    expect(rows.single.durationSeconds, 45);
    expect(sessionRepository.calls, hasLength(1));
    expect(scheduler.activeCount, 0);
  });

  testWidgets('app lifecycle changes are forwarded to the tracker', (
    tester,
  ) async {
    await seedBook(id: 'book');
    final sessionRepository = ReadingSessionRepository(
      database,
      clock: clock.call,
    );
    final scheduler = FakeTimerScheduler();
    ReadingSessionTracker? tracker;
    await pumpReader(
      tester,
      sessionTrackerFactory: createTestSessionTrackerFactory(
        clock: clock.call,
        repository: sessionRepository,
        timerScheduler: scheduler,
        onCreated: (created) => tracker = created,
      ),
    );
    expect(tracker!.isActive, isTrue);
    clock.advance(const Duration(seconds: 20));

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      const StringCodec().encodeMessage('AppLifecycleState.paused'),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(tracker!.isBackgrounded, isTrue);
    expect(tracker!.isActive, isFalse);
    expect(scheduler.activeCount, 0);

    clock.advance(const Duration(seconds: 10));
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      const StringCodec().encodeMessage('AppLifecycleState.resumed'),
      (_) {},
    );
    await tester.pump();
    expect(tracker!.isBackgrounded, isFalse);
    expect(tracker!.isActive, isTrue);
    expect(scheduler.activeCount, 1);

    clock.advance(const Duration(seconds: 5));
    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();

    final rows = await sessionRepository.getSessions(bookId: 'book');
    expect(rows.map((row) => row.durationSeconds), [20, 5]);
  });

  testWidgets('missing book and missing file create no session tracker', (
    tester,
  ) async {
    final created = <String>[];
    final factory = createTestSessionTrackerFactory(
      clock: clock.call,
      onCreated: (tracker) => created.add(tracker.bookId),
    );
    await pumpReader(tester, bookId: 'missing', sessionTrackerFactory: factory);
    expect(find.text('This book is not in the library.'), findsOneWidget);
    expect(created, isEmpty);

    await seedBook(id: 'book', writeFile: false);
    await pumpReader(tester, bookId: 'book', sessionTrackerFactory: factory);
    expect(find.text('The book file is missing.'), findsOneWidget);
    expect(created, isEmpty);
    expect(
      await ReadingSessionRepository(database, clock: clock.call).getSessions(),
      isEmpty,
    );
  });
  testWidgets('arrow keys and volume keys turn pages without typing focus', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2]);
    expect(find.text('Page 2 / 12'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1]);

    await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeUp);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1]);

    await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeDown);
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1, 2]);

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'wise/reader_keys',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onVolumeKey', 'up'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1, 2, 1]);

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'wise/reader_keys',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onVolumeKey', 'down'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1, 2, 1, 2]);
  });

  testWidgets('Android side taps turn pages right and left', (tester) async {
    await seedBook(id: 'book');
    await pumpReader(tester, platform: TargetPlatform.android);

    final surface = find.byKey(const ValueKey('fake-reader-surface'));
    final rect = tester.getRect(surface);
    await tester.tapAt(Offset(rect.left + rect.width * 0.85, rect.center.dy));
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2]);

    final nextRect = tester.getRect(surface);
    await tester.tapAt(
      Offset(nextRect.left + nextRect.width * 0.15, nextRect.center.dy),
    );
    await tester.pumpAndSettle();
    expect(fake.goToPageCalls, [2, 1]);
  });

  testWidgets('dismissing a selection with a side tap does not turn pages', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester, platform: TargetPlatform.android);
    fake.emitSelection(
      ReaderSelection([
        ReaderSelectionRange(
          locator: PdfLocator(page: 1, offsetX: 0, offsetY: 0, zoom: 1),
          text: 'Quote',
        ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );

    final rect = tester.getRect(
      find.byKey(const ValueKey('fake-reader-surface')),
    );
    await tester.tapAt(Offset(rect.left + rect.width * 0.85, rect.center.dy));
    await tester.pumpAndSettle();

    expect(fake.goToPageCalls, isEmpty);
    expect(fake.clearSelectionCalls, 1);
    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
    expect(find.text('Page 1 / 12'), findsOneWidget);
  });

  testWidgets('selection hint and overlaid controls do not reflow the PDF', (
    tester,
  ) async {
    await seedBook(id: 'book');
    await pumpReader(tester, platform: TargetPlatform.android);
    final surface = find.byKey(const ValueKey('fake-reader-surface'));
    final before = tester.getRect(surface);
    final selection = ReaderSelection([
      ReaderSelectionRange(
        locator: PdfLocator(page: 1, offsetX: 0, offsetY: 0, zoom: 1),
        text: 'Quote',
      ),
    ]);

    fake.emitSelection(selection);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(tester.getRect(surface), before);

    final clearRect = tester.getRect(surface);
    await tester.tapAt(Offset(clearRect.left + 20, clearRect.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);

    final center = tester.getRect(surface).center;
    await tester.tapAt(center);
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(tester.getRect(surface), before);

    fake.emitSelection(selection);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(tester.getRect(surface), before);
    expect(tester.takeException(), isNull);
  });
}

class DelayedReaderRepository extends ReaderRepository {
  DelayedReaderRepository(super.db, {super.clock});

  Completer<void>? gate;

  @override
  Future<ReadingProgress?> getProgress(String bookId) async {
    final pending = gate;
    if (pending != null) await pending.future;
    return super.getProgress(bookId);
  }
}

class GatedReadingSessionRepository extends ReadingSessionRepository {
  GatedReadingSessionRepository(super.db, {super.clock});

  final List<({DateTime startedAt, DateTime endedAt})> calls = [];
  Completer<void>? saveGate;

  @override
  Future<List<ReadingSession>> recordSegment({
    required String bookId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    calls.add((startedAt: startedAt, endedAt: endedAt));
    final gate = saveGate;
    if (gate != null) {
      saveGate = null;
      await gate.future;
    }
    return super.recordSegment(
      bookId: bookId,
      startedAt: startedAt,
      endedAt: endedAt,
    );
  }
}
