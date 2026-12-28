import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wise/app/app.dart';
import 'package:wise/app/router.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/design/wise_icons.dart';
import 'package:wise/features/library/data/book_file_picker.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_management_service.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/library/presentation/widgets/library_book_card.dart';
import 'package:wise/features/library/presentation/widgets/reading_status_button.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;
  late ReaderRepository readerRepository;
  late FakeBookFilePicker picker;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_details_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    readerRepository = ReaderRepository(database, clock: clock.call);
    picker = FakeBookFilePicker();
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<void> seedBook({
    required String id,
    required String title,
    String? subtitle,
    String? description,
    List<String> authors = const [],
    BookFormat format = BookFormat.pdf,
    int fileSize = 2048,
    int? pageCount,
    ReadingStatus status = ReadingStatus.toRead,
    int? rating,
    String? coverPath,
  }) async {
    await repository.insertImportedBook(
      id: id,
      title: title,
      subtitle: subtitle,
      description: description,
      authors: authors,
      format: format,
      fileHash: id.padRight(64, '0').substring(0, 64),
      fileSize: fileSize,
      pageCount: pageCount,
      filePath: 'books/$id.${format.extension}',
      coverPath: coverPath,
      status: status,
    );
    if (rating != null) {
      await repository.updateRating(id, rating);
    }
  }

  String writeBookFile(String relativePath) {
    final file = storage.resolve(relativePath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
    return relativePath;
  }

  String writeCover(String id) {
    final file = storage.resolve('covers/$id.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([4, 5, 6]);
    return 'covers/$id.png';
  }

  Widget app({Map<int, String>? chapterLabels}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        bookRepositoryProvider.overrideWithValue(repository),
        bookStorageProvider.overrideWith((ref) => storage),
        bookFilePickerProvider.overrideWithValue(picker),
        readerRepositoryProvider.overrideWithValue(readerRepository),
        if (chapterLabels != null)
          bookChapterLabelsProvider.overrideWith(
            (ref, bookId) async => chapterLabels,
          ),
      ],
      child: const WiseApp(),
    );
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(360, 900),
    Map<int, String>? chapterLabels,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(chapterLabels: chapterLabels));
    await tester.pumpAndSettle();
  }

  Future<void> openFirstBook(WidgetTester tester) async {
    final card = find.byType(LibraryBookRow).first;
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Future<void> openFirstGridBook(WidgetTester tester) async {
    final card = find.byType(LibraryBookGridCard).first;
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  testWidgets('shows Read for both PDF and EPUB books', (tester) async {
    writeBookFile('books/plain.pdf');
    await seedBook(id: 'plain', title: 'Plain PDF');
    await pumpApp(tester);
    await openFirstBook(tester);

    expect(find.byKey(const ValueKey('read-book')), findsOneWidget);
    expect(find.byKey(const ValueKey('epub-reader-note')), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    writeBookFile('books/quiet.epub');
    await seedBook(id: 'quiet', title: 'Quiet EPUB', format: BookFormat.epub);
    await tester.pumpAndSettle();
    await openFirstBook(tester);

    expect(find.byKey(const ValueKey('read-book')), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.byKey(const ValueKey('epub-reader-note')), findsNothing);
  });

  testWidgets('EPUB Book details shows Continue reading with progress', (
    tester,
  ) async {
    writeBookFile('books/quiet.epub');
    await seedBook(id: 'quiet', title: 'Quiet EPUB', format: BookFormat.epub);
    await readerRepository.saveProgress(
      bookId: 'quiet',
      locator: EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.65,
    );
    await pumpApp(tester);
    await openFirstBook(tester);

    expect(find.byKey(const ValueKey('read-book')), findsOneWidget);
    expect(find.text('Continue reading'), findsOneWidget);
    expect(find.text('Read'), findsNothing);
  });

  testWidgets('Read changes to Continue reading when progress exists', (
    tester,
  ) async {
    writeBookFile('books/plain.pdf');
    await seedBook(id: 'plain', title: 'Plain PDF', pageCount: 12);
    await pumpApp(tester);
    await openFirstBook(tester);
    expect(find.text('Read'), findsOneWidget);

    await readerRepository.saveProgress(
      bookId: 'plain',
      locator: PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1),
      percent: 0.25,
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue reading'), findsOneWidget);
    expect(find.text('Read'), findsNothing);
  });

  testWidgets('shows the stored metadata, status and rating', (tester) async {
    final cover = writeCover('quiet');
    writeBookFile('books/quiet.epub');
    await seedBook(
      id: 'quiet',
      title: 'The Quiet Slope',
      subtitle: 'A field note',
      description: 'A short book about wise reading.',
      authors: ['Ada Lovelace', 'Grace Hopper'],
      format: BookFormat.epub,
      fileSize: 2048,
      pageCount: 42,
      status: ReadingStatus.reading,
      rating: 3,
      coverPath: cover,
    );

    await pumpApp(tester);
    await openFirstBook(tester);

    expect(find.text('The Quiet Slope'), findsWidgets);
    expect(find.text('A field note'), findsOneWidget);
    expect(find.text('Ada Lovelace, Grace Hopper'), findsWidgets);
    expect(find.text('EPUB'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.text('42 PP'), findsOneWidget);
    expect(find.text('3 / 5'), findsWidgets);
    expect(find.text('A short book about wise reading.'), findsOneWidget);
    expect(find.textContaining('stay on this device'), findsNothing);
    expect(find.byKey(const ValueKey('details-kicker')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('details-progress-strip')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('details-highlights-empty')),
      findsOneWidget,
    );
    expect(find.text('No highlights yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('status-reading')), findsOneWidget);
    expect(find.byKey(const ValueKey('rating-3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a live notes and highlights preview', (tester) async {
    writeBookFile('books/quiet.epub');
    await seedBook(
      id: 'quiet',
      title: 'The Quiet Slope',
      format: BookFormat.epub,
    );
    final added = await readerRepository.addHighlights(
      bookId: 'quiet',
      drafts: [
        HighlightDraft(
          locator: EpubLocator(
            cfi: 'epubcfi(/6/2!/4/2)',
            cfiRange: 'epubcfi(/6/2!/4/2,/1:0,/1:5)',
            chapterIndex: 0,
          ),
          color: HighlightColor.yellow,
          text: 'A selected line',
          note: 'A margin note',
        ),
      ],
    );

    await pumpApp(tester);
    await openFirstBook(tester);

    expect(find.text('NOTES & HIGHLIGHTS'), findsOneWidget);
    expect(
      find.byKey(ValueKey('details-highlight-${added.single.id}')),
      findsOneWidget,
    );
    expect(find.text('A selected line'), findsOneWidget);
    expect(find.text('A margin note'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('details-highlights-empty')),
      findsNothing,
    );
    expect(find.textContaining('stay on this device'), findsNothing);
  });

  testWidgets('hides a missing page count and description', (tester) async {
    await seedBook(id: 'plain', title: 'Plain book');

    await pumpApp(tester);
    await openFirstBook(tester);

    expect(find.text('PAGES'), findsNothing);
    expect(find.text('ABOUT'), findsNothing);
    expect(find.text('Unrated'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('status changes persist and update reading timestamps', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'Status Book');
    await pumpApp(tester);
    await openFirstBook(tester);

    final statusButtons = find.byType(ReadingStatusCircleButton);
    expect(statusButtons, findsNWidgets(ReadingStatus.values.length));
    for (var index = 0; index < ReadingStatus.values.length; index++) {
      final size = tester.getSize(statusButtons.at(index));
      expect(size.width, lessThanOrEqualTo(40));
      expect(size.height, lessThanOrEqualTo(40));
    }

    var before = await repository.getBook('book');
    clock.advance();
    await tester.ensureVisible(find.byKey(const ValueKey('status-reading')));
    await tester.tap(find.byKey(const ValueKey('status-reading')));
    await tester.pumpAndSettle();

    var book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.reading);
    expect(book.startedAt, isNotNull);
    expect(book.updatedAt.isAfter(before!.updatedAt), isTrue);

    clock.advance();
    await tester.ensureVisible(find.byKey(const ValueKey('status-finished')));
    await tester.tap(find.byKey(const ValueKey('status-finished')));
    await tester.pumpAndSettle();

    book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.finished);
    expect(book.finishedAt, isNotNull);
    final startedAt = book.startedAt;

    clock.advance();
    await tester.ensureVisible(find.byKey(const ValueKey('status-paused')));
    await tester.tap(find.byKey(const ValueKey('status-paused')));
    await tester.pumpAndSettle();

    book = await repository.getBook('book');
    expect(book!.status, ReadingStatus.paused);
    expect(book.finishedAt, isNull);
    expect(book.startedAt, startedAt);
  });

  testWidgets(
    'details status controls use icons matching the library filters',
    (tester) async {
      await seedBook(id: 'book', title: 'Status Book');
      await pumpApp(tester);
      await openFirstBook(tester);

      const expected = <String, WiseIcons>{
        'to_read': WiseIcons.bookmark,
        'reading': WiseIcons.reading,
        'finished': WiseIcons.checkCircle,
        'paused': WiseIcons.pause,
        'abandoned': WiseIcons.archive,
      };
      for (final entry in expected.entries) {
        final button = find.byKey(ValueKey('status-${entry.key}'));
        final icon = find.descendant(
          of: button,
          matching: find.byType(WiseIcon),
        );
        expect(icon, findsOneWidget);
        expect(tester.widget<WiseIcon>(icon).icon, entry.value);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rating changes persist and selecting it again clears it', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'Rating Book');
    await pumpApp(tester);
    await openFirstBook(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('rating-4')));
    await tester.tap(find.byKey(const ValueKey('rating-4')));
    await tester.pumpAndSettle();
    var book = await repository.getBook('book');
    expect(book!.rating, 4);

    await tester.ensureVisible(find.byKey(const ValueKey('rating-4')));
    await tester.tap(find.byKey(const ValueKey('rating-4')));
    await tester.pumpAndSettle();
    book = await repository.getBook('book');
    expect(book!.rating, isNull);
  });

  testWidgets('removing a book hides it and deletes its local files', (
    tester,
  ) async {
    final cover = writeCover('remove');
    final bookFile = writeBookFile('books/remove.pdf');
    await seedBook(id: 'remove', title: 'Remove Me', coverPath: cover);

    await pumpApp(tester);
    await openFirstBook(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('remove-book')));
    await tester.tap(find.byKey(const ValueKey('remove-book')));
    await tester.pumpAndSettle();

    expect(find.text('Remove this book?'), findsOneWidget);
    expect(
      find.text('Deletes the local file and cover. This cannot be undone.'),
      findsOneWidget,
    );
    await _confirmRemoval(tester);

    expect(find.byType(LibraryBookRow), findsNothing);
    expect(find.text('No books yet.'), findsOneWidget);

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(1));
    expect(rows.single.deletedAt, isNotNull);
    expect(storage.resolve(bookFile).existsSync(), isFalse);
    expect(storage.resolve(cover).existsSync(), isFalse);
  });

  testWidgets('a failed file deletion still hides the book', (tester) async {
    final cover = writeCover('stuck');
    final bookFile = writeBookFile('books/stuck.pdf');
    await seedBook(id: 'stuck', title: 'Stuck File', coverPath: cover);
    final failingStorage = FailingDeleteStorage(root);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          bookRepositoryProvider.overrideWithValue(repository),
          bookStorageProvider.overrideWith((ref) => storage),
          bookFilePickerProvider.overrideWithValue(picker),
          readerRepositoryProvider.overrideWithValue(readerRepository),
          libraryManagementServiceProvider.overrideWith(
            (ref) async => LibraryManagementService(
              repository: repository,
              storage: failingStorage,
            ),
          ),
        ],
        child: const WiseApp(),
      ),
    );
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();

    await openFirstBook(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('remove-book')));
    await tester.tap(find.byKey(const ValueKey('remove-book')));
    await tester.pumpAndSettle();
    await _confirmRemoval(tester);

    expect(find.byType(LibraryBookRow), findsNothing);
    expect(find.text('No books yet.'), findsOneWidget);

    final rows = await database.select(database.books).get();
    expect(rows.single.deletedAt, isNotNull);
    expect(storage.resolve(bookFile).existsSync(), isTrue);
    expect(storage.resolve(cover).existsSync(), isFalse);
  });

  testWidgets('changes the local file name next to Remove book', (
    tester,
  ) async {
    writeBookFile('books/quiet.pdf');
    await seedBook(id: 'quiet', title: 'The Quiet Slope');

    await pumpApp(tester);
    await openFirstBook(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('change-file-name')));
    await tester.tap(find.byKey(const ValueKey('change-file-name')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rename-file-dialog')), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('rename-file-field')),
    );
    expect(field.controller!.text, 'The Quiet Slope');

    await tester.enterText(
      find.byKey(const ValueKey('rename-file-field')),
      'Quiet Slope Copy',
    );
    await tester.tap(find.byKey(const ValueKey('rename-file-confirm')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final book = await repository.getBook('quiet');
    expect(find.byKey(const ValueKey('rename-file-dialog')), findsNothing);
    expect(book!.filePath, 'books/Quiet Slope Copy.pdf');
    expect(storage.resolve('books/quiet.pdf').existsSync(), isFalse);
    expect(storage.resolve('books/Quiet Slope Copy.pdf').existsSync(), isTrue);
    expect(find.text('File name changed.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('shows validation and collision errors in the rename flow', (
    tester,
  ) async {
    writeBookFile('books/quiet.pdf');
    await seedBook(id: 'quiet', title: 'The Quiet Slope');
    writeBookFile('books/Existing.pdf');

    await pumpApp(tester);
    await openFirstBook(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('change-file-name')));
    await tester.tap(find.byKey(const ValueKey('change-file-name')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('rename-file-field')),
      'bad/name',
    );
    await tester.tap(find.byKey(const ValueKey('rename-file-confirm')));
    await tester.pump();
    expect(find.textContaining('cannot contain slashes'), findsOneWidget);
    expect(find.byKey(const ValueKey('rename-file-dialog')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('rename-file-field')),
      'Existing',
    );
    await tester.tap(find.byKey(const ValueKey('rename-file-confirm')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('already exists'), findsOneWidget);
    expect((await repository.getBook('quiet'))!.filePath, 'books/quiet.pdf');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('highlights preview shows the actual EPUB chapter label', (
    tester,
  ) async {
    writeBookFile('books/chapter.epub');
    await seedBook(
      id: 'chapter',
      title: 'The Quiet Slope',
      format: BookFormat.epub,
    );
    await readerRepository.addHighlights(
      bookId: 'chapter',
      drafts: [
        HighlightDraft(
          locator: EpubLocator(
            cfi: 'epubcfi(/6/8!/4/2)',
            cfiRange: 'epubcfi(/6/8!/4/2,/1:0,/1:8)',
            chapterIndex: 3,
          ),
          color: HighlightColor.blue,
          text: 'An orchard line',
        ),
      ],
    );

    await pumpApp(tester, chapterLabels: const {3: 'Chapter 4: The Orchard'});
    await openFirstBook(tester);

    expect(find.text('Chapter 4: The Orchard'), findsOneWidget);
    expect(find.text('Chapter 4'), findsNothing);
  });

  testWidgets('an unknown identifier shows the not-found state', (
    tester,
  ) async {
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WiseApp)),
    );
    container.read(routerProvider).go('/library/not-there');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('details-not-found')), findsOneWidget);
    expect(find.text('This book is not in the library.'), findsOneWidget);

    await tester.tap(find.text('Back to the library'));
    await tester.pumpAndSettle();
    expect(find.text('No books yet.'), findsOneWidget);
  });

  testWidgets('returning from details preserves the shelf query', (
    tester,
  ) async {
    await seedBook(id: 'dune', title: 'Dune', authors: ['Frank Herbert']);
    await seedBook(id: 'omens', title: 'Good Omens', authors: ['Neil Gaiman']);
    await pumpApp(tester);

    await tester.enterText(find.byType(TextField), 'dune');
    await tester.pumpAndSettle();
    await openFirstBook(tester);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'dune');
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Good Omens'), findsNothing);
  });

  testWidgets('uses compact and wide layouts without overflow', (tester) async {
    await seedBook(id: 'book', title: 'Layout Book', pageCount: 12);
    await seedBook(id: 'other', title: 'Other Book');

    await pumpApp(tester);
    await openFirstBook(tester);
    expect(find.byKey(const ValueKey('details-compact')), findsOneWidget);
    expect(find.byKey(const ValueKey('details-wide')), findsNothing);
    expect(
      tester
          .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
          .currentIndex,
      0,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();

    await openFirstGridBook(tester);
    expect(find.byKey(const ValueKey('details-wide')), findsOneWidget);
    expect(find.byKey(const ValueKey('details-compact')), findsNothing);
    expect(find.byKey(const ValueKey('app-shell-rail')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _confirmRemoval(WidgetTester tester) async {
  await tester.tap(find.text('Remove'));
  await tester.pump();
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

class FakeBookFilePicker implements BookFilePicker {
  @override
  Future<List<PickedBookFile>> pickBooks() async => [];
}

class FailingDeleteStorage extends BookStorage {
  FailingDeleteStorage(super.root);

  @override
  Future<void> deleteBookFile(String relativePath) async {
    throw const FileSystemException('delete denied');
  }
}
