import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/app/app.dart';
import 'package:wise/app/splash_screen.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';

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
    root = await Directory.systemTemp.createTemp('wise_reading_');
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
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> seedBook({
    required String id,
    String title = 'The Quiet Slope',
    List<String> authors = const ['Ada Lovelace'],
    BookFormat format = BookFormat.pdf,
    int? pageCount = 12,
  }) async {
    final relativePath = 'books/$id.${format.extension}';
    await repository.insertImportedBook(
      id: id,
      title: title,
      authors: authors,
      format: format,
      fileHash: id.padRight(64, '0').substring(0, 64),
      fileSize: 100,
      pageCount: pageCount,
      filePath: relativePath,
    );
    final file = storage.resolve(relativePath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
  }

  Widget app() {
    return ProviderScope(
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
    );
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(360, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  Future<void> openReading(WidgetTester tester) async {
    await tester.tap(find.text('Reading').first);
    await tester.pumpAndSettle();
  }

  PdfLocator locator(int page) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: 1);
  }

  testWidgets('shows the empty state and goes to the library', (tester) async {
    await pumpApp(tester);
    await openReading(tester);

    expect(find.text('Nothing open.'), findsOneWidget);
    expect(find.text('Open a PDF or EPUB from the library.'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-go-library')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-go-library')));
    await tester.pumpAndSettle();
    expect(find.text('No books yet.'), findsOneWidget);
  });

  testWidgets('tapping Reading opens the latest PDF directly in the reader', (
    tester,
  ) async {
    await seedBook(id: 'older', title: 'Older Book');
    await repository.markOpened('older');
    clock.advance(const Duration(hours: 1));
    await seedBook(id: 'book', title: 'The Quiet Slope', pageCount: 12);
    await repository.markOpened('book');
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(5),
      percent: 5 / 12,
    );

    await pumpApp(tester);
    await openReading(tester);

    expect(find.byKey(const ValueKey('reading-continue-card')), findsNothing);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(fake.restoreCalls.single, locator(5));
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  testWidgets('back from Reading opens directly on the Library', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'The Quiet Slope');
    await repository.markOpened('book');
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(5),
      percent: 5 / 12,
    );

    await pumpApp(tester);
    await openReading(tester);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('fake-reader-surface')), findsNothing);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('library-continue-card')), findsOneWidget);
  });

  testWidgets('opens the latest EPUB and restores its CFI', (tester) async {
    fake.dispose();
    fake = FakeReaderDocumentController(format: BookFormat.epub);
    await seedBook(
      id: 'epub',
      title: 'Quiet EPUB',
      format: BookFormat.epub,
      pageCount: null,
    );
    await repository.markOpened('epub');
    await readerRepository.saveProgress(
      bookId: 'epub',
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.65,
    );

    await pumpApp(tester);
    await openReading(tester);

    expect(find.byKey(const ValueKey('reading-continue-card')), findsNothing);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(fake.restoreCalls.single, isA<EpubLocator>());
    final restored = fake.restoreCalls.single as EpubLocator;
    expect(restored.cfi, 'epubcfi(/6/8!/4/2)');
    expect(restored.chapterIndex, 3);
  });
}
