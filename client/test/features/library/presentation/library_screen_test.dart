import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_file_picker.dart';
import 'package:wise/features/library/data/book_import_service.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/incoming_book_service.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/library_book.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/library/presentation/library_screen.dart';
import 'package:wise/design/sisyphus_motifs.dart';
import 'package:wise/design/wise_icons.dart';
import 'package:wise/features/library/presentation/widgets/reading_status_button.dart';
import 'package:wise/features/library/presentation/widgets/library_book_card.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;
  late FakeBookFilePicker picker;
  late FakeUiBookImportService importService;
  late ReaderRepository readerRepository;
  late FakeIncomingBookSource incomingSource;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_library_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    picker = FakeBookFilePicker();
    importService = FakeUiBookImportService(
      picker: picker,
      storage: storage,
      repository: repository,
    );
    readerRepository = ReaderRepository(database, clock: clock.call);
    incomingSource = FakeIncomingBookSource();
  });

  tearDown(() async {
    importService.dispose();
    incomingSource.dispose();
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<LibraryBook> addBook({
    required String id,
    required String title,
    String? subtitle,
    List<String> authors = const [],
    ReadingStatus status = ReadingStatus.toRead,
    BookFormat format = BookFormat.pdf,
    String? coverPath,
  }) async {
    final hash = id.padRight(64, '0').substring(0, 64);
    await repository.insertImportedBook(
      id: id,
      title: title,
      subtitle: subtitle,
      authors: authors,
      format: format,
      fileHash: hash,
      fileSize: 100,
      filePath: 'books/$id.${format.extension}',
      status: status,
      coverPath: coverPath,
    );
    clock.advance(const Duration(minutes: 1));
    return (await repository.findActiveByFileIdentity(hash, format))!;
  }

  String addCover(String id) {
    final image = img.Image(width: 4, height: 6);
    final file = storage.resolve('covers/$id.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(img.encodePng(image));
    return 'covers/$id.png';
  }

  Widget app() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        bookRepositoryProvider.overrideWithValue(repository),
        bookStorageProvider.overrideWith((ref) => storage),
        bookImportServiceProvider.overrideWith((ref) async => importService),
        bookFilePickerProvider.overrideWithValue(picker),
        incomingBookServiceProvider.overrideWithValue(incomingSource),
        readerRepositoryProvider.overrideWithValue(readerRepository),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: LibraryScreen()),
      ),
    );
  }

  Future<void> pumpScreen(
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

  Future<void> changeSize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  testWidgets('shows the empty library and the import action', (tester) async {
    await pumpScreen(tester);

    expect(find.text('No books yet.'), findsOneWidget);
    expect(find.text('Import a PDF or EPUB to begin.'), findsOneWidget);
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Import a book'), findsOneWidget);
    expect(find.byType(LibraryBookRow), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows books with authors, status and a cover', (tester) async {
    final cover = addCover('dune');
    await addBook(
      id: 'dune',
      title: 'Dune',
      authors: ['Frank Herbert'],
      coverPath: cover,
    );
    await addBook(
      id: 'omens',
      title: 'Good Omens',
      authors: ['Neil Gaiman', 'Terry Pratchett'],
      status: ReadingStatus.reading,
      format: BookFormat.epub,
    );

    await pumpScreen(tester);

    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Frank Herbert'), findsOneWidget);
    expect(find.text('Good Omens'), findsWidgets);
    expect(find.textContaining('PDF'), findsOneWidget);
    expect(find.textContaining('EPUB'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(LibraryBookRow), findsNWidgets(2));
  });

  testWidgets('search matches title, subtitle and author and can be cleared', (
    tester,
  ) async {
    await addBook(
      id: 'dune',
      title: 'Dune',
      subtitle: 'Book One',
      authors: ['Frank Herbert'],
    );
    await addBook(id: 'omens', title: 'Good Omens', authors: ['Neil Gaiman']);
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'dune');
    await tester.pumpAndSettle();
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Good Omens'), findsNothing);

    await tester.enterText(find.byType(TextField), 'book one');
    await tester.pumpAndSettle();
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Good Omens'), findsNothing);

    await tester.enterText(find.byType(TextField), 'gaiman');
    await tester.pumpAndSettle();
    expect(find.text('Dune'), findsNothing);
    expect(find.text('Good Omens'), findsWidgets);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Good Omens'), findsWidgets);
  });

  testWidgets('sorts by recent, title and author', (tester) async {
    await addBook(id: 'zebra', title: 'Zebra', authors: ['Zoe Author']);
    await addBook(id: 'apple', title: 'apple', authors: ['Bob Author']);
    await addBook(id: 'mango', title: 'Mango', authors: ['alice Author']);
    await (database.update(database.books)
          ..where((book) => book.id.equals('zebra')))
        .write(BooksCompanion(lastOpenedAt: Value(clock.current)));

    await pumpScreen(tester);

    List<String> titles() => tester
        .widgetList<LibraryBookRow>(find.byType(LibraryBookRow))
        .map((row) => row.book.title)
        .toList();

    expect(titles(), ['Zebra', 'Mango', 'apple']);

    await tester.tap(find.byKey(const ValueKey('library-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(titles(), ['apple', 'Mango', 'Zebra']);

    await tester.tap(find.byKey(const ValueKey('library-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Author'));
    await tester.pumpAndSettle();
    expect(titles(), ['Mango', 'apple', 'Zebra']);
  });

  testWidgets('filters by reading status with compact icon controls', (
    tester,
  ) async {
    await addBook(id: 'read', title: 'Read', status: ReadingStatus.reading);
    await addBook(id: 'done', title: 'Done', status: ReadingStatus.finished);
    await addBook(id: 'later', title: 'Later', status: ReadingStatus.toRead);

    await pumpScreen(tester);

    const labels = {
      'all': 'ALL',
      'toRead': 'TO READ',
      'reading': 'READING',
      'finished': 'FINISHED',
      'paused': 'PAUSED',
      'abandoned': 'ABANDONED',
    };
    for (final entry in labels.entries) {
      expect(
        find.byKey(ValueKey('library-filter-${entry.key}')),
        findsOneWidget,
      );
      expect(find.byTooltip(entry.value), findsOneWidget);
    }
    expect(find.textContaining('00'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('library-toolbar')),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    for (final filter in labels.keys) {
      final rect = tester.getRect(
        find.byKey(ValueKey('library-filter-$filter')),
      );
      expect(rect.width, lessThanOrEqualTo(40));
      expect(rect.height, lessThanOrEqualTo(40));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    }

    await tester.tap(find.byKey(const ValueKey('library-filter-reading')));
    await tester.pumpAndSettle();
    expect(find.text('Read'), findsWidgets);
    expect(find.text('Done'), findsNothing);
    expect(find.text('Later'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('library-filter-all')));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryBookRow), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filter row uses custom icons without circular controls', (
    tester,
  ) async {
    await pumpScreen(tester);

    const icons = <String, WiseIcons>{
      'all': WiseIcons.all,
      'toRead': WiseIcons.bookmark,
      'reading': WiseIcons.reading,
      'finished': WiseIcons.checkCircle,
      'paused': WiseIcons.pause,
      'abandoned': WiseIcons.archive,
    };
    expect(find.byType(ReadingStatusCircleButton), findsNothing);
    for (final entry in icons.entries) {
      final button = find.byKey(ValueKey('library-filter-${entry.key}'));
      expect(button, findsOneWidget);
      final icon = find.descendant(of: button, matching: find.byType(WiseIcon));
      expect(icon, findsOneWidget);
      final widget = tester.widget<WiseIcon>(icon);
      expect(widget.icon, entry.value);
      expect(widget.size, greaterThanOrEqualTo(23));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact Continue Reading card is contained and stays compact', (
    tester,
  ) async {
    await addBook(
      id: 'book-0',
      title: 'A reasonably long book title for the compact card',
      authors: ['Ada Lovelace'],
    );
    await repository.markOpened('book-0');
    await readerRepository.saveProgress(
      bookId: 'book-0',
      locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.3,
    );
    await pumpScreen(tester, size: const Size(360, 900));

    final card = find.byKey(const ValueKey('library-continue-card'));
    expect(card, findsOneWidget);
    expect(tester.getSize(card).height, lessThanOrEqualTo(110));
    expect(find.byKey(const ValueKey('library-resume-book')), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Ada Lovelace')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('CONTINUE READING'),
      ),
      findsNothing,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byKey(const ValueKey('library-search-icon')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'scrolling collapses search, sort and Continue Reading into one row',
    (tester) async {
      for (var index = 0; index < 10; index++) {
        await addBook(
          id: 'book-$index',
          title: 'Book $index',
          authors: ['Author $index'],
        );
      }
      await repository.markOpened('book-0');
      await readerRepository.saveProgress(
        bookId: 'book-0',
        locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
        percent: 0.3,
      );
      await pumpScreen(tester, size: const Size(360, 700));

      final hero = find.byKey(const ValueKey('library-continue-card'));
      final expandedRect = tester.getRect(hero);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byKey(const ValueKey('library-search-icon')), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final midwayRect = tester.getRect(hero);
      expect(midwayRect.top, lessThan(expandedRect.top));
      expect(tester.takeException(), isNull);

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final collapsedRect = tester.getRect(hero);
      expect(find.byKey(const ValueKey('library-search-icon')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byKey(const ValueKey('library-sort-menu')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-continue-compact')),
        findsOneWidget,
      );
      expect(collapsedRect.height, lessThan(expandedRect.height));
      expect(collapsedRect.top, lessThan(expandedRect.top));

      final searchRect = tester.getRect(
        find.byKey(const ValueKey('library-search-icon')),
      );
      final sortRect = tester.getRect(
        find.byKey(const ValueKey('library-sort-menu')),
      );
      expect(searchRect.left, lessThan(sortRect.left));
      expect(sortRect.left, lessThan(collapsedRect.left));
      expect(
        (searchRect.center.dy - collapsedRect.center.dy).abs(),
        lessThan(2),
      );

      await tester.tap(find.byKey(const ValueKey('library-search-icon')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byKey(const ValueKey('library-search-icon')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact filters minify while scrolling down and return at top', (
    tester,
  ) async {
    for (var index = 0; index < 8; index++) {
      await addBook(
        id: 'book-$index',
        title: 'Book $index',
        authors: ['Author $index'],
      );
    }
    await pumpScreen(tester, size: const Size(360, 700));
    final toolbar = find.byKey(const ValueKey('library-toolbar'));
    final expandedHeight = tester.getSize(toolbar).height;
    expect(find.byKey(const ValueKey('library-filter-all')), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-filter-all')), findsNothing);
    expect(tester.getSize(toolbar).height, lessThan(expandedHeight));

    await tester.drag(find.byType(ListView), const Offset(0, 420));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-filter-all')), findsOneWidget);
    expect(tester.getSize(toolbar).height, expandedHeight);
  });

  testWidgets('import result toast dismisses automatically', (tester) async {
    await pumpScreen(tester);
    final source = _sourceFile(root, 'Auto_Dismiss.pdf', [9, 9, 9]);
    picker.files = [_pickedFile(source)];

    await tester.tap(find.byKey(const ValueKey('library-import')));
    await _settleImport(tester);

    expect(find.byKey(const ValueKey('import-result-toast')), findsOneWidget);
    expect(find.textContaining('1 imported'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-result-toast')), findsNothing);
    expect(find.byType(LibraryBookRow), findsOneWidget);
  });

  testWidgets('shows no results and resets the query', (tester) async {
    await addBook(id: 'one', title: 'One', authors: ['Ada Lovelace']);
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
    expect(
      find.text('No matches. Try another search or clear filters.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reset search and filters'));
    await tester.pumpAndSettle();
    expect(find.text('One'), findsWidgets);
    expect(find.text('Nothing matches.'), findsNothing);
  });

  testWidgets('uses rows and grids at compact, medium and wide widths', (
    tester,
  ) async {
    for (var index = 0; index < 8; index++) {
      await addBook(
        id: 'book-$index',
        title: 'Book $index',
        authors: ['Author $index'],
      );
    }

    await pumpScreen(tester, size: const Size(360, 900));
    expect(find.byType(LibraryBookRow), findsWidgets);
    expect(find.byType(LibraryBookGridCard), findsNothing);
    expect(tester.takeException(), isNull);

    await changeSize(tester, const Size(800, 900));
    expect(find.byType(LibraryBookRow), findsNothing);
    expect(find.byType(LibraryBookGridCard), findsWidgets);
    expect(tester.takeException(), isNull);

    await changeSize(tester, const Size(1400, 900));
    expect(find.byType(LibraryBookGridCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('imports a book and updates the shelf', (tester) async {
    await pumpScreen(tester);
    final source = _sourceFile(root, 'Imported_Book.pdf', [1, 2, 3]);
    picker.files = [_pickedFile(source)];

    await tester.tap(find.text('Import'));
    await _settleImport(tester);

    expect(find.text('Imported Book'), findsWidgets);
    expect(find.textContaining('1 imported'), findsOneWidget);
    expect(find.textContaining('0 failed'), findsOneWidget);
    expect(find.byType(LibraryBookRow), findsOneWidget);
  });

  testWidgets('a duplicate import shows the existing book only once', (
    tester,
  ) async {
    await pumpScreen(tester);
    final source = _sourceFile(root, 'Repeated.pdf', [4, 5, 6]);
    picker.files = [_pickedFile(source)];

    await tester.tap(find.text('Import'));
    await _settleImport(tester);
    await tester.tap(find.text('Import'));
    await _settleImport(tester);

    expect(find.byType(LibraryBookRow), findsOneWidget);
    expect(find.textContaining('1 duplicate'), findsOneWidget);
    expect(
      find.textContaining('Already in the library: Repeated'),
      findsOneWidget,
    );
  });

  testWidgets('imports files received from the Android share or open menu', (
    tester,
  ) async {
    await pumpScreen(tester);
    final source = _sourceFile(root, 'Shared_Book.epub', [4, 5, 6]);
    incomingSource.emit([
      PickedBookFile(
        displayName: 'Shared_Book.epub',
        format: BookFormat.epub,
        openRead: source.openRead,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(importService.importFilesCalls, hasLength(1));
    expect(
      importService.importFilesCalls.single.single.displayName,
      'Shared_Book.epub',
    );
    expect(find.textContaining('1 imported'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed import keeps the shelf usable', (tester) async {
    await addBook(id: 'one', title: 'One');
    await pumpScreen(tester);
    final source = _sourceFile(root, 'Unsupported.mp3', [7, 8]);
    picker.files = [
      PickedBookFile(
        displayName: 'Unsupported.mp3',
        format: BookFormat.pdf,
        openRead: source.openRead,
      ),
    ];

    await tester.tap(find.text('Import'));
    await _settleImport(tester);

    expect(find.textContaining('1 failed'), findsOneWidget);
    expect(find.textContaining('Only PDF and EPUB'), findsOneWidget);
    expect(find.text('One'), findsWidgets);
    expect(find.byType(LibraryBookRow), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the Continue Reading hero card and card progress', (
    tester,
  ) async {
    await addBook(id: 'one', title: 'One', authors: ['Ada Lovelace']);
    await repository.markOpened('one');
    await readerRepository.saveProgress(
      bookId: 'one',
      locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.34,
    );

    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('library-continue-card'));
    expect(card, findsOneWidget);
    expect(find.byKey(const ValueKey('library-progress-bar')), findsOneWidget);
    expect(find.byType(SlopeProgressBar), findsOneWidget);
    expect(find.byKey(const ValueKey('library-resume-book')), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Ada Lovelace')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('CONTINUE READING'),
      ),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('book-progress-bar-one')), findsOneWidget);
    expect(find.text('34%'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-continue-card')), findsNothing);
  });

  testWidgets('compact toolbar stays short and filters remain reachable', (
    tester,
  ) async {
    await addBook(id: 'one', title: 'One');
    await pumpScreen(tester, size: const Size(360, 800));

    final toolbar = tester.getSize(
      find.byKey(const ValueKey('library-toolbar')),
    );
    expect(toolbar.height, lessThan(140));
    final filter = tester.getSize(
      find.byKey(const ValueKey('library-filter-all')),
    );
    expect(filter.height, lessThanOrEqualTo(40));
    expect(find.byKey(const ValueKey('library-sort-menu')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Continue Reading compacts when the shelf scrolls down', (
    tester,
  ) async {
    for (var index = 0; index < 10; index++) {
      await addBook(
        id: 'book-$index',
        title: 'Book $index',
        authors: ['Author $index'],
      );
    }
    await repository.markOpened('book-0');
    await readerRepository.saveProgress(
      bookId: 'book-0',
      locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.3,
    );
    await pumpScreen(tester, size: const Size(360, 700));

    final expandedHeight = tester
        .getSize(find.byKey(const ValueKey('library-continue-card')))
        .height;
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsNothing,
    );

    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsOneWidget,
    );
    final compactHeight = tester
        .getSize(find.byKey(const ValueKey('library-continue-card')))
        .height;
    expect(compactHeight, lessThan(expandedHeight));

    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('library-resume-book')), findsOneWidget);
  });

  testWidgets(
    'Windows collapsed Continue Reading docks in the filter row with a short slope',
    (tester) async {
      for (var index = 0; index < 18; index++) {
        await addBook(
          id: 'book-$index',
          title: 'Book $index',
          authors: ['Author $index'],
        );
      }
      await repository.markOpened('book-0');
      await readerRepository.saveProgress(
        bookId: 'book-0',
        locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
        percent: 0.3,
      );
      await pumpScreen(tester, size: const Size(1200, 800));

      final hero = find.byKey(const ValueKey('library-continue-card'));
      final filterRow = find.byKey(const ValueKey('library-filter-wrap'));
      expect(hero, findsOneWidget);
      final expandedHeroRect = tester.getRect(hero);
      final filterRowRect = tester.getRect(filterRow);
      expect(expandedHeroRect.top, greaterThan(filterRowRect.bottom));

      await tester.drag(find.byType(GridView), const Offset(0, -220));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('library-continue-compact')),
        findsOneWidget,
      );
      final collapsedHeroRect = tester.getRect(hero);
      final collapsedFilterRect = tester.getRect(filterRow);
      expect(collapsedHeroRect.width, closeTo(collapsedFilterRect.width, 0.5));
      expect(collapsedHeroRect.height, closeTo(40, 0.5));
      expect(collapsedHeroRect.top, closeTo(collapsedFilterRect.top, 0.5));
      final toolbarRect = tester.getRect(
        find.byKey(const ValueKey('library-toolbar')),
      );
      expect(collapsedHeroRect.right, closeTo(toolbarRect.right - 16, 0.5));
      expect(collapsedHeroRect.left, greaterThan(collapsedFilterRect.right));

      for (final filter in [
        'all',
        'toRead',
        'reading',
        'finished',
        'paused',
        'abandoned',
      ]) {
        final button = find.byKey(ValueKey('library-filter-$filter'));
        expect(button, findsOneWidget);
        final buttonRect = tester.getRect(button);
        expect(buttonRect.right, lessThanOrEqualTo(collapsedHeroRect.left));
      }

      final progressBar = find.byKey(const ValueKey('library-progress-bar'));
      expect(progressBar, findsOneWidget);
      final barSize = tester.getSize(progressBar);
      expect(barSize.width, greaterThan(0));
      expect(barSize.width, lessThanOrEqualTo(104.5));
      expect(barSize.width, lessThan(collapsedHeroRect.width / 2));
      expect(barSize.height, 14);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Continue Reading compacts on a swipe even when the shelf fits', (
    tester,
  ) async {
    await addBook(id: 'only', title: 'Only Book', authors: ['Ada']);
    await repository.markOpened('only');
    await pumpScreen(tester, size: const Size(360, 700));
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsNothing,
    );

    await tester.drag(find.byType(ListView), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsOneWidget,
    );

    await tester.drag(find.byType(ListView), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsNothing,
    );
  });

  testWidgets('compacts the hero on short viewports without overflow', (
    tester,
  ) async {
    await addBook(id: 'only', title: 'Only Book', authors: ['Ada']);
    await repository.markOpened('only');
    await readerRepository.saveProgress(
      bookId: 'only',
      locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.3,
    );
    await pumpScreen(tester, size: const Size(360, 800));
    expect(find.byKey(const ValueKey('library-continue-card')), findsOneWidget);

    await changeSize(tester, const Size(360, 480));
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('library-continue-compact')),
      findsOneWidget,
    );

    await changeSize(tester, const Size(360, 240));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('library-continue-card')), findsNothing);
  });
}

class FakeBookFilePicker implements BookFilePicker {
  List<PickedBookFile> files = [];

  @override
  Future<List<PickedBookFile>> pickBooks() async => files;
}

PickedBookFile _pickedFile(File file) {
  return PickedBookFile(
    displayName: p.basename(file.path),
    format: BookFormat.pdf,
    openRead: file.openRead,
  );
}

File _sourceFile(Directory root, String name, List<int> bytes) {
  final directory = Directory(p.join(root.path, 'source'))
    ..createSync(recursive: true);
  final file = File(p.join(directory.path, name));
  file.writeAsBytesSync(bytes);
  return file;
}

Future<void> _settleImport(WidgetTester tester) => tester.pumpAndSettle();

/// Exercises the screen's import flow without touching the file system.
class FakeUiBookImportService extends BookImportService {
  FakeUiBookImportService({
    required super.picker,
    required super.storage,
    required super.repository,
  });

  int calls = 0;
  final List<List<PickedBookFile>> importFilesCalls = [];

  @override
  Future<ImportReport> importFiles(List<PickedBookFile> files) async {
    importFilesCalls.add(List.of(files));
    final file = files.first;
    return ImportReport(
      imported: [
        LibraryBook(
          id: 'incoming-${file.displayName.hashCode}',
          title: titleFromFileName(file.displayName),
          authors: const [],
          format: file.format,
          status: ReadingStatus.toRead,
          importedAt: DateTime.now().toUtc(),
        ),
      ],
    );
  }

  @override
  Future<ImportReport> pickAndImport() async {
    final files = await picker.pickBooks();
    if (files.isEmpty) return ImportReport.empty;
    calls++;

    final file = files.first;
    final format = BookFormat.fromFileName(file.displayName);
    if (format == null || format != file.format) {
      return ImportReport(
        failures: [
          ImportFailure(
            file.displayName,
            'Only PDF and EPUB files can be imported.',
          ),
        ],
      );
    }

    final hash = file.displayName
        .toLowerCase()
        .padRight(64, 'a')
        .substring(0, 64);
    final existing = await repository.findActiveByFileIdentity(hash, format);
    if (existing != null) return ImportReport(duplicates: [existing]);

    final id = 'imported-$calls-${file.displayName.hashCode}';
    await repository.insertImportedBook(
      id: id,
      title: titleFromFileName(file.displayName),
      format: format,
      fileHash: hash,
      fileSize: 3,
      filePath: 'books/$id.${format.extension}',
    );
    final book = await repository.findActiveByFileIdentity(hash, format);
    return ImportReport(imported: [book!]);
  }
}

class FakeIncomingBookSource implements IncomingBookSource {
  final StreamController<List<PickedBookFile>> _files =
      StreamController<List<PickedBookFile>>.broadcast();

  @override
  Stream<List<PickedBookFile>> get files => _files.stream;

  @override
  Future<void> refresh() async {}

  void emit(List<PickedBookFile> files) {
    _files.add(files);
  }

  @override
  void dispose() {
    unawaited(_files.close());
  }
}
