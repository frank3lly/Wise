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
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';

import '../../../helpers/fake_reader.dart';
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
        readerDocumentControllerFactoryProvider.overrideWithValue(
          (book, filePath) => fake,
        ),
        readerSurfaceBuilderProvider.overrideWithValue(
          ({
            required context,
            required controller,
            required filePath,
            required initialPageNumber,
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
    expect(find.text('This PDF has no table of contents.'), findsOneWidget);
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

    await tester.tap(find.byKey(const ValueKey('reader-panel-tab-search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('reader-action-search')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-action-search')),
        matching: find.byIcon(Icons.search),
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
      ..emitChange();
    await tester.pumpAndSettle();
    expect(find.text('2 / 5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-next')));
    await tester.pumpAndSettle();
    expect(session.nextCalls, 1);
    expect(find.text('3 / 5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-previous')));
    await tester.pumpAndSettle();
    expect(session.previousCalls, 1);
    expect(find.text('2 / 5'), findsOneWidget);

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
    expect(find.text('This PDF has no searchable text layer.'), findsOneWidget);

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
}
