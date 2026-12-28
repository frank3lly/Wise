import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/wise_icons.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/bookmark.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/domain/reader_search_session.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';
import 'package:wise/features/reading/presentation/widgets/reader_bookmarks_panel.dart';

import '../../../helpers/fake_reader.dart';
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
    root = await Directory.systemTemp.createTemp('wise_panels_');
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

  Future<void> seedBook() async {
    await repository.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      authors: const ['Ada Lovelace'],
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 100,
      filePath: 'books/book.pdf',
    );
    final file = storage.resolve('books/book.pdf');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
  }

  Widget readerApp() {
    final router = GoRouter(
      initialLocation: '/reader/book',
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
      child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    );
  }

  Future<void> pumpReader(
    WidgetTester tester, {
    Size size = const Size(800, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(readerApp());
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester, String tabId) async {
    await tester.tap(find.byKey(ValueKey('reader-action-$tabId')));
    await tester.pumpAndSettle();
  }

  testWidgets('wide Contents shows the nested outline, jumps and collapses', (
    tester,
  ) async {
    fake.outlineEntries = const [
      ReaderOutlineEntry(
        title: 'Part One',
        destination: 'dest-part-one',
        children: [
          ReaderOutlineEntry(title: 'Chapter 1', destination: 'dest-one'),
          ReaderOutlineEntry(title: 'Chapter 2'),
        ],
      ),
      ReaderOutlineEntry(title: 'Part Two', destination: 'dest-two'),
    ];
    await seedBook();
    await pumpReader(tester);

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('reader-panel-side')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-panel')), findsOneWidget);
    expect(find.text('Part One'), findsWidgets);
    expect(find.byKey(const ValueKey('outline-entry-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline-entry-0.0')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline-entry-0.1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('outline-entry-0')));
    await tester.pumpAndSettle();
    expect(fake.jumpedOutline?.title, 'Part One');
    expect(fake.goToPageCalls, isEmpty);

    final disabled = tester.widget<TextButton>(
      find.byKey(const ValueKey('outline-entry-0.1')),
    );
    expect(disabled.onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('outline-toggle-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('outline-entry-0.0')), findsNothing);
    expect(find.byKey(const ValueKey('outline-entry-0.1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('outline-toggle-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('outline-entry-0.0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel')), findsNothing);
    expect(fake.goToPageCalls, isEmpty);
  });

  testWidgets('Contents shows a deliberate message when there is no outline', (
    tester,
  ) async {
    fake.outlineEntries = const [];
    await seedBook();
    await pumpReader(tester);

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('outline-empty')), findsOneWidget);
    expect(find.text('This book has no table of contents.'), findsOneWidget);
  });

  testWidgets('wide top bar actions toggle and switch panel tabs', (
    tester,
  ) async {
    fake.outlineEntries = const [
      ReaderOutlineEntry(title: 'Part One', destination: 'dest-one'),
    ];
    await seedBook();
    await pumpReader(tester);

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('outline-entry-0')), findsOneWidget);

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('reader-panel')), findsNothing);

    await openPanel(tester, 'search');
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline-entry-0')), findsNothing);

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('outline-entry-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('search-field')), findsNothing);
    expect(fake.goToPageCalls, isEmpty);
  });

  testWidgets('compact panel is a bottom sheet with handle and close action', (
    tester,
  ) async {
    fake.outlineEntries = const [
      ReaderOutlineEntry(title: 'Part One', destination: 'dest-one'),
    ];
    await seedBook();
    await pumpReader(tester, size: const Size(360, 800));

    await openPanel(tester, 'contents');
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-panel-handle')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline-entry-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    final contentsHeight = tester
        .getSize(find.byKey(const ValueKey('reader-panel-sheet')))
        .height;
    expect(contentsHeight, closeTo(800 * 0.72, 1));

    await tester.tap(find.byKey(const ValueKey('reader-panel-tab-search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
    final initialSearchHeight = tester
        .getSize(find.byKey(const ValueKey('reader-panel-sheet')))
        .height;
    expect(initialSearchHeight, closeTo(contentsHeight, 1));
    expect(tester.takeException(), isNull);

    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final searchHeight = tester
        .getSize(find.byKey(const ValueKey('reader-panel-sheet')))
        .height;
    expect(searchHeight, closeTo(contentsHeight, 1));

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('reader-action-search')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-action-search')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is WiseIcon && widget.icon == WiseIcons.search,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('panels fit at 360, 800 and 1400 logical pixels', (tester) async {
    fake.outlineEntries = const [
      ReaderOutlineEntry(
        title: 'A very long outline entry title that must wrap or truncate',
        destination: 'dest',
      ),
    ];
    await seedBook();
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'contents');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    await openPanel(tester, 'contents');
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('search debounces queries, navigates matches and clears', (
    tester,
  ) async {
    final session = FakeReaderSearchSession();
    fake.searchSessionFactory = () => session;
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'search');

    expect(session.startCalls, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(session.startCalls, isEmpty);

    await tester.pump(const Duration(milliseconds: 200));
    expect(session.startCalls, ['needle']);

    session
      ..matchCount = 5
      ..currentIndex = 1
      ..isComplete = true
      ..occurrencesOverride = [
        for (var index = 0; index < 5; index++)
          ReaderSearchOccurrence(
            index: index,
            chapterLabel: index < 2 ? 'Chapter One' : 'Chapter Two',
            pageNumber: 10 + index,
            excerpt: 'needle match ${index + 1}',
          ),
      ]
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-occurrences')), findsOneWidget);
    expect(find.text('Chapter One'), findsNWidgets(2));
    expect(find.text('Chapter Two'), findsNWidgets(3));
    expect(find.text('Page 11'), findsOneWidget);
    expect(find.text('needle match 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-next')));
    await tester.pumpAndSettle();
    expect(session.nextCalls, 1);
    expect(find.text('3 / 5'), findsOneWidget);
    expect(session.goToMatchCalls, 0);

    await tester.tap(find.byKey(const ValueKey('search-previous')));
    await tester.pumpAndSettle();
    expect(session.previousCalls, 1);
    expect(find.text('2 / 5'), findsOneWidget);
    expect(session.goToMatchCalls, 0);

    await tester.tap(find.byKey(const ValueKey('search-occurrence-select-3')));
    await tester.pumpAndSettle();
    expect(session.selectMatchCalls, [3]);
    expect(find.text('4 / 5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-occurrence-go-3')));
    await tester.pumpAndSettle();
    expect(session.selectMatchCalls, [3, 3]);
    expect(session.goToMatchCalls, 1);

    await tester.tap(find.byKey(const ValueKey('search-clear')));
    await tester.pumpAndSettle();
    expect(session.clearCalls, greaterThanOrEqualTo(1));
    expect(session.matchCount, 0);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-field')),
    );
    expect(field.controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('search-next')), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('search-field')), 'slope');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(session.startCalls, ['needle', 'slope']);
  });

  testWidgets('search panel shows scanning, results, unavailable and errors', (
    tester,
  ) async {
    final session = FakeReaderSearchSession();
    fake.searchSessionFactory = () => session;
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'search');

    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    session
      ..matchCount = 2
      ..currentIndex = 0
      ..isSearching = true
      ..searchingPageNumber = 4
      ..totalPageCount = 12
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.text('Searching page 4 of 12…'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);

    session
      ..isSearching = false
      ..matchCount = 0
      ..currentIndex = null
      ..isComplete = true
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-no-results')), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('search-next')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('search-previous')))
          .onPressed,
      isNull,
    );

    session
      ..hasUnavailableText = true
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-unavailable')), findsOneWidget);
    expect(find.text('This book has no searchable text.'), findsOneWidget);

    session
      ..hasUnavailableText = false
      ..hasPartialText = true
      ..matchCount = 2
      ..currentIndex = 0
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-partial')), findsOneWidget);

    session
      ..hasPartialText = false
      ..error = StateError('boom')
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
  });

  testWidgets('compact search go to page jumps and closes the sheet', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'search');
    final session = fake.createdSearchSessions.single;
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    session
      ..matchCount = 2
      ..currentIndex = 0
      ..isComplete = true
      ..emitChange();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('search-occurrence-go-0')));
    await tester.pumpAndSettle();

    expect(session.selectMatchCalls, [0]);
    expect(session.goToMatchCalls, 1);
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    expect(fake.goToPageCalls, isEmpty);
  });

  testWidgets('compact search lists occurrences with chapter, page and jump', (
    tester,
  ) async {
    final session = FakeReaderSearchSession();
    fake.searchSessionFactory = () => session;
    await seedBook();
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'search');
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    session
      ..matchCount = 2
      ..currentIndex = 0
      ..isComplete = true
      ..occurrencesOverride = const [
        ReaderSearchOccurrence(
          index: 0,
          chapterLabel: 'Chapter III',
          pageNumber: 12,
          excerpt: 'A needle in the first chapter.',
        ),
        ReaderSearchOccurrence(
          index: 1,
          chapterLabel: 'Chapter IV',
          pageNumber: 28,
          excerpt: 'Another needle later in the book.',
        ),
      ]
      ..emitChange();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('search-occurrences')), findsOneWidget);
    expect(find.text('Chapter III'), findsOneWidget);
    expect(find.text('Page 12'), findsOneWidget);
    expect(find.text('A needle in the first chapter.'), findsOneWidget);
    expect(find.text('Chapter IV'), findsOneWidget);
    expect(find.text('Page 28'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('search-occurrence-go-0')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('search-occurrence-select-1')));
    await tester.pumpAndSettle();
    expect(session.selectMatchCalls, [1]);
    expect(session.currentIndex, 1);
    expect(find.text('2 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-occurrence-go-1')));
    await tester.pumpAndSettle();
    expect(session.selectMatchCalls, [1, 1]);
    expect(session.goToMatchCalls, 1);
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
  });

  testWidgets('closing the search panel clears and disposes the session', (
    tester,
  ) async {
    final session = FakeReaderSearchSession();
    fake.searchSessionFactory = () => session;
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'search');

    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'needle',
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(session.startCalls, ['needle']);

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(session.clearCalls, greaterThanOrEqualTo(1));
    expect(session.disposed, isTrue);
  });

  testWidgets('search session is created only after the viewer is ready', (
    tester,
  ) async {
    fake = FakeReaderDocumentController(isReady: false);
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'search');
    expect(fake.createdSearchSessions, isEmpty);
    expect(find.byKey(const ValueKey('search-not-ready')), findsOneWidget);

    fake.isReady = true;
    await tester.pumpAndSettle();
    expect(fake.createdSearchSessions, hasLength(1));
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
  });

  PdfLocator bookmarkLocator(int page) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: 1);
  }

  testWidgets(
    'bookmarks panel adds at the current position and updates count',
    (tester) async {
      await seedBook();
      await pumpReader(tester);
      fake.emitPosition(bookmarkLocator(3));
      await tester.pump();

      await openPanel(tester, 'bookmarks');
      expect(find.byKey(const ValueKey('bookmarks-empty')), findsOneWidget);
      expect(find.text('Bookmarks 0'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bookmark-add')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bookmarks-empty')), findsNothing);
      expect(find.text('Page 3'), findsWidgets);
      expect(find.text('Bookmarks 1'), findsOneWidget);

      final row = await database.select(database.bookmarkEntries).getSingle();
      expect(ReadingLocator.decode(row.locator), bookmarkLocator(3));
      expect(row.label, isNull);
    },
  );

  testWidgets('bookmark labels can be edited and cleared', (tester) async {
    await seedBook();
    final created = await readerRepository.addBookmark(
      bookId: 'book',
      locator: bookmarkLocator(4),
      label: 'Start',
    );
    await pumpReader(tester);
    await openPanel(tester, 'bookmarks');
    expect(
      find.byKey(ValueKey('bookmark-title-${created.id}')),
      findsOneWidget,
    );
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Bookmarks 1'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('bookmark-edit-${created.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit bookmark label'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('bookmark-label-field')),
      '  Chapter 3  ',
    );
    await tester.tap(find.byKey(const ValueKey('bookmark-label-save')));
    await tester.pumpAndSettle();
    expect(find.text('Chapter 3'), findsOneWidget);
    var row = await database.select(database.bookmarkEntries).getSingle();
    expect(row.label, 'Chapter 3');
    expect(row.createdAt, created.createdAt);
    expect(ReadingLocator.decode(row.locator), created.locator);

    await tester.tap(find.byKey(ValueKey('bookmark-edit-${created.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bookmark-label-clear')));
    await tester.tap(find.byKey(const ValueKey('bookmark-label-save')));
    await tester.pumpAndSettle();
    expect(find.text('Page 4'), findsWidgets);
    row = await database.select(database.bookmarkEntries).getSingle();
    expect(row.label, isNull);
  });

  testWidgets('deleting a bookmark asks for confirmation and removes it', (
    tester,
  ) async {
    await seedBook();
    final created = await readerRepository.addBookmark(
      bookId: 'book',
      locator: bookmarkLocator(2),
    );
    await pumpReader(tester);
    await openPanel(tester, 'bookmarks');

    await tester.tap(find.byKey(ValueKey('bookmark-delete-${created.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Delete this bookmark?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('bookmark-item-${created.id}')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('bookmark-delete-${created.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bookmark-delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('bookmark-item-${created.id}')), findsNothing);
    expect(find.byKey(const ValueKey('bookmarks-empty')), findsOneWidget);
    expect(find.text('Bookmarks 0'), findsOneWidget);

    final rows = await database.select(database.bookmarkEntries).get();
    expect(rows.single.deletedAt, isNotNull);
  });

  testWidgets('jumping to a bookmark restores its locator', (tester) async {
    await seedBook();
    final locator = bookmarkLocator(6);
    final created = await readerRepository.addBookmark(
      bookId: 'book',
      locator: locator,
    );
    await pumpReader(tester);
    await openPanel(tester, 'bookmarks');

    await tester.tap(find.byKey(ValueKey('bookmark-jump-${created.id}')));
    await tester.pumpAndSettle();
    expect(fake.restoreCalls, contains(locator));
    expect(find.byKey(const ValueKey('reader-panel')), findsOneWidget);
  });

  testWidgets('jumping to a bookmark closes the compact panel', (tester) async {
    await seedBook();
    final locator = bookmarkLocator(7);
    final created = await readerRepository.addBookmark(
      bookId: 'book',
      locator: locator,
    );
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'bookmarks');

    await tester.tap(find.byKey(ValueKey('bookmark-jump-${created.id}')));
    await tester.pumpAndSettle();
    expect(fake.restoreCalls, contains(locator));
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    expect(find.text('Page 7 / 12'), findsOneWidget);
  });

  testWidgets('add bookmark is disabled before the viewer is ready', (
    tester,
  ) async {
    fake = FakeReaderDocumentController(isReady: false);
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'bookmarks');
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('bookmark-add')))
          .onPressed,
      isNull,
    );

    fake.isReady = true;
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('bookmark-add')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('failed bookmark write shows a message and keeps the list', (
    tester,
  ) async {
    await seedBook();
    final existing = await readerRepository.addBookmark(
      bookId: 'book',
      locator: bookmarkLocator(2),
      label: 'Existing',
    );
    readerRepository = FailingBookmarkRepository(database, clock: clock.call);
    await pumpReader(tester);
    await openPanel(tester, 'bookmarks');
    expect(
      find.byKey(ValueKey('bookmark-item-${existing.id}')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('bookmark-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmark-error')), findsOneWidget);
    expect(find.text('The bookmark could not be saved.'), findsOneWidget);
    expect(
      find.byKey(ValueKey('bookmark-item-${existing.id}')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
  });

  testWidgets('bookmarks panel fits at 360, 800 and 1400 pixels', (
    tester,
  ) async {
    await seedBook();
    await readerRepository.addBookmark(
      bookId: 'book',
      locator: bookmarkLocator(3),
      label: 'A very long bookmark label that must wrap or truncate cleanly',
    );
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'bookmarks');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    await openPanel(tester, 'bookmarks');
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('bookmarks panel shows loading and error states', (tester) async {
    readerRepository = PendingBookmarksRepository(database, clock: clock.call);
    final localFake = FakeReaderDocumentController();
    addTearDown(localFake.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerRepositoryProvider.overrideWithValue(readerRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 600,
              child: ReaderBookmarksPanel(
                bookId: 'book',
                controller: localFake,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('bookmarks-loading')), findsOneWidget);

    readerRepository = ErrorBookmarksRepository(database, clock: clock.call);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerRepositoryProvider.overrideWithValue(readerRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 600,
              child: ReaderBookmarksPanel(
                bookId: 'book',
                controller: localFake,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmarks-error')), findsOneWidget);
  });

  testWidgets('panels use EPUB chapter labels and explicit labels', (
    tester,
  ) async {
    await seedBook();
    await readerRepository.addBookmark(
      bookId: 'book',
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
    );
    await readerRepository.addBookmark(
      bookId: 'book',
      locator: EpubLocator(cfi: 'epubcfi(/6/10!/4/2)', chapterIndex: 4),
      label: 'Start here',
    );
    await readerRepository.addHighlights(
      bookId: 'book',
      drafts: [
        HighlightDraft(
          locator: EpubLocator(
            cfi: 'epubcfi(/6/12!/4/2)',
            cfiRange: 'epubcfi(/6/12!/4/2,/1:0,/1:5)',
            chapterIndex: 5,
          ),
          color: HighlightColor.blue,
          text: 'Selected EPUB text',
        ),
      ],
    );
    await pumpReader(tester);

    await openPanel(tester, 'bookmarks');
    expect(find.textContaining('Chapter 4'), findsWidgets);
    expect(find.text('Start here'), findsOneWidget);
    expect(find.textContaining('Chapter 5'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-panel')),
        matching: find.textContaining('Page '),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();

    await openPanel(tester, 'highlights');
    expect(find.textContaining('Chapter 6'), findsWidgets);
    expect(find.text('Selected EPUB text'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-panel')),
        matching: find.textContaining('Page '),
      ),
      findsNothing,
    );
  });
}

class FailingBookmarkRepository extends ReaderRepository {
  FailingBookmarkRepository(super.db, {super.clock});

  @override
  Future<Bookmark> addBookmark({
    required String bookId,
    required ReadingLocator locator,
    String? label,
  }) async {
    throw StateError('write failed');
  }
}

class PendingBookmarksRepository extends ReaderRepository {
  PendingBookmarksRepository(super.db, {super.clock});

  final Completer<List<Bookmark>> _pending = Completer<List<Bookmark>>();

  @override
  Stream<List<Bookmark>> watchBookmarks(String bookId) {
    return Stream<List<Bookmark>>.fromFuture(_pending.future);
  }
}

class ErrorBookmarksRepository extends ReaderRepository {
  ErrorBookmarksRepository(super.db, {super.clock});

  @override
  Stream<List<Bookmark>> watchBookmarks(String bookId) {
    return Stream<List<Bookmark>>.error(StateError('load failed'));
  }
}
