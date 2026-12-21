import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/app/app.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/presentation/widgets/book_cover.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/design/sisyphus_motifs.dart';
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
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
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

  Future<void> openReading(
    WidgetTester tester, {
    Size size = const Size(360, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reading').first);
    await tester.pumpAndSettle();
  }

  PdfLocator locator(int page) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: 1);
  }

  testWidgets('shows the empty state and goes to the library', (tester) async {
    await openReading(tester);

    expect(find.text('Nothing open.'), findsOneWidget);
    expect(
      find.text('Open a PDF or EPUB from the library.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reading-go-library')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-go-library')));
    await tester.pumpAndSettle();
    expect(find.text('No books yet.'), findsOneWidget);
  });

  testWidgets('shows the last opened PDF with progress and resumes it', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'The Quiet Slope', pageCount: 12);
    await repository.markOpened('book');
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(5),
      percent: 5 / 12,
    );

    await openReading(tester);
    expect(find.byKey(const ValueKey('reading-continue-card')), findsOneWidget);
    expect(find.byType(BookCover), findsOneWidget);
    expect(find.text('The Quiet Slope'), findsWidgets);
    expect(find.text('Ada Lovelace'), findsWidgets);
    expect(find.byKey(const ValueKey('reading-progress-bar')), findsOneWidget);
    final bar = tester.widget<SlopeProgressBar>(
      find.byKey(const ValueKey('reading-progress-bar')),
    );
    expect(bar.progress, closeTo(5 / 12, 1e-9));
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('Page 5 of 12'), findsOneWidget);
    expect(find.byKey(const ValueKey('continue-reading')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('continue-reading')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(fake.restoreCalls.single, locator(5));
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  testWidgets('continue card refreshes when progress changes', (tester) async {
    await seedBook(id: 'book');
    await repository.markOpened('book');
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(3),
      percent: 0.25,
    );
    await openReading(tester);
    expect(find.text('25%'), findsOneWidget);

    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(9),
      percent: 0.75,
    );
    await tester.pumpAndSettle();
    expect(find.text('75%'), findsOneWidget);
    final bar = tester.widget<SlopeProgressBar>(
      find.byKey(const ValueKey('reading-progress-bar')),
    );
    expect(bar.progress, closeTo(0.75, 1e-9));
  });

  testWidgets('shows an EPUB continue card, progress and opens the reader', (
    tester,
  ) async {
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
    await openReading(tester);

    expect(find.byKey(const ValueKey('reading-unsupported')), findsNothing);
    expect(find.byKey(const ValueKey('reading-continue-card')), findsOneWidget);
    expect(find.byType(BookCover), findsOneWidget);
    expect(find.text('Quiet EPUB'), findsWidgets);
    expect(find.text('Ada Lovelace'), findsWidgets);
    expect(find.byKey(const ValueKey('reading-progress-bar')), findsOneWidget);
    expect(find.text('65%'), findsOneWidget);
    expect(find.text('EPUB'), findsOneWidget);
    expect(find.textContaining('Page '), findsNothing);
    expect(find.byKey(const ValueKey('continue-reading')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('continue-reading')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(fake.restoreCalls.single, isA<EpubLocator>());
    final restored = fake.restoreCalls.single as EpubLocator;
    expect(restored.cfi, 'epubcfi(/6/8!/4/2)');
    expect(restored.chapterIndex, 3);
  });

  testWidgets('EPUB continue card updates when progress changes', (
    tester,
  ) async {
    await seedBook(id: 'epub', title: 'Quiet EPUB', format: BookFormat.epub);
    await repository.markOpened('epub');
    await readerRepository.saveProgress(
      bookId: 'epub',
      locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
      percent: 0.1,
    );
    await openReading(tester);
    expect(find.text('10%'), findsOneWidget);

    await readerRepository.saveProgress(
      bookId: 'epub',
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.6,
    );
    await tester.pumpAndSettle();
    expect(find.text('60%'), findsOneWidget);
    final bar = tester.widget<SlopeProgressBar>(
      find.byKey(const ValueKey('reading-progress-bar')),
    );
    expect(bar.progress, closeTo(0.6, 1e-9));
    expect(find.text('EPUB'), findsOneWidget);
  });

  testWidgets('reading screen does not overflow at 360, 800 and 1400 widths', (
    tester,
  ) async {
    await seedBook(
      id: 'book',
      title: 'A very long book title that must not overflow the continue card',
      authors: const ['Ada Lovelace', 'Grace Hopper'],
    );
    await repository.markOpened('book');
    await readerRepository.saveProgress(
      bookId: 'book',
      locator: locator(5),
      percent: 5 / 12,
    );

    await openReading(tester, size: const Size(360, 900));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
