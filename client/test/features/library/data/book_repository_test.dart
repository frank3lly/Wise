import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/library_sort.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/library/domain/reading_status_filter.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;

  setUp(() {
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
  });

  tearDown(() => database.close());

  Future<void> addBook({
    required String id,
    required String title,
    String? subtitle,
    List<String> authors = const [],
    String? fileHash,
    BookFormat format = BookFormat.pdf,
    ReadingStatus status = ReadingStatus.toRead,
  }) {
    return repository.insertImportedBook(
      id: id,
      title: title,
      subtitle: subtitle,
      authors: authors,
      format: format,
      fileHash: fileHash ?? id.padRight(64, '0').substring(0, 64),
      fileSize: 100,
      filePath: 'books/$id.${format.extension}',
      status: status,
    );
  }

  Future<List<String>> shelf({
    String search = '',
    LibrarySort sort = LibrarySort.recent,
    ReadingStatusFilter filter = ReadingStatusFilter.all,
  }) async {
    final books = await repository
        .watchLibrary(search: search, sort: sort, filter: filter)
        .first;
    return books.map((book) => book.title).toList();
  }

  test('inserts a book with authors and reads them in order', () async {
    await addBook(
      id: 'good-omens',
      title: 'Good Omens',
      authors: ['Neil Gaiman', 'Terry Pratchett'],
    );

    final book = await repository.getBook('good-omens');

    expect(book, isNotNull);
    expect(book!.authors.map((author) => author.name), [
      'Neil Gaiman',
      'Terry Pratchett',
    ]);
    expect(book.format, BookFormat.pdf);
    expect(book.status, ReadingStatus.toRead);
    expect(book.filePath, 'books/good-omens.pdf');
    expect(book.importedAt, clock.current);
    expect(book.createdAt, clock.current);
    expect(book.updatedAt, clock.current);
  });

  test('reuses authors by trimmed, case-insensitive name', () async {
    await addBook(
      id: 'one',
      title: 'Good Omens',
      authors: ['Neil Gaiman', 'Terry Pratchett'],
    );
    await addBook(
      id: 'two',
      title: 'American Gods',
      authors: ['  neil gaiman  ', ''],
    );

    final authors = await database.select(database.authors).get();
    final second = await repository.getBook('two');

    expect(authors, hasLength(2));
    expect(
      authors.map((author) => author.name),
      containsAll(['Neil Gaiman', 'Terry Pratchett']),
    );
    expect(second!.authors.single.name, 'Neil Gaiman');
  });

  test(
    'search matches title, subtitle and author case-insensitively',
    () async {
      await addBook(
        id: 'dune',
        title: 'Dune',
        subtitle: 'Book One of the Dune Chronicles',
        authors: ['Frank Herbert'],
      );
      await addBook(
        id: 'omens',
        title: 'Good Omens',
        authors: ['Neil Gaiman', 'Terry Pratchett'],
      );

      expect(await shelf(search: 'DUNE'), ['Dune']);
      expect(await shelf(search: 'chronicles'), ['Dune']);
      expect(await shelf(search: 'gAiMaN'), ['Good Omens']);
      expect(await shelf(search: 'pratchett'), ['Good Omens']);
      expect(await shelf(search: 'nothing'), isEmpty);
      expect(await shelf(search: '   '), hasLength(2));
    },
  );

  test('sorts by recent, title and author', () async {
    await addBook(id: 'zebra', title: 'Zebra', authors: ['Zoe Author']);
    clock.advance(const Duration(hours: 1));
    await addBook(id: 'apple', title: 'apple', authors: ['Bob Author']);
    clock.advance(const Duration(hours: 1));
    await addBook(id: 'mango', title: 'Mango', authors: ['alice Author']);

    await (database.update(database.books)
          ..where((book) => book.id.equals('zebra')))
        .write(BooksCompanion(lastOpenedAt: Value(clock.current)));

    expect(await shelf(), ['Zebra', 'Mango', 'apple']);
    expect(await shelf(sort: LibrarySort.title), ['apple', 'Mango', 'Zebra']);
    expect(await shelf(sort: LibrarySort.author), ['Mango', 'apple', 'Zebra']);
  });

  test('recent order falls back to the import date', () async {
    await addBook(id: 'old', title: 'Old');
    clock.advance(const Duration(days: 2));
    await addBook(id: 'new', title: 'New');

    expect(await shelf(), ['New', 'Old']);
  });

  test(
    'status filters select one status and counts exclude deleted rows',
    () async {
      for (final status in ReadingStatus.values) {
        await addBook(
          id: status.wireValue,
          title: status.label,
          status: status,
        );
        clock.advance(const Duration(minutes: 1));
      }

      var counts = await repository.watchStatusCounts().first;
      expect(counts, {for (final status in ReadingStatus.values) status: 1});

      for (final filter in ReadingStatusFilter.values) {
        final titles = await shelf(filter: filter);
        if (filter == ReadingStatusFilter.all) {
          expect(titles, hasLength(ReadingStatus.values.length));
        } else {
          expect(titles, [filter.status!.label]);
        }
      }

      await repository.softDelete('paused');
      counts = await repository.watchStatusCounts().first;

      expect(counts[ReadingStatus.paused], 0);
      expect(counts[ReadingStatus.reading], 1);
      expect(await shelf(filter: ReadingStatusFilter.paused), isEmpty);
      expect(await shelf(), hasLength(ReadingStatus.values.length - 1));
    },
  );

  test(
    'status changes update the status, timestamps and reading dates',
    () async {
      await addBook(id: 'one', title: 'One');
      final inserted = await repository.getBook('one');
      expect(inserted!.updatedAt, clock.current);
      expect(inserted.startedAt, isNull);
      expect(inserted.finishedAt, isNull);

      clock.advance();
      await repository.updateStatus('one', ReadingStatus.reading);
      var book = await repository.getBook('one');
      expect(book!.status, ReadingStatus.reading);
      expect(book.updatedAt, clock.current);
      expect(book.startedAt, clock.current);
      expect(book.finishedAt, isNull);

      clock.advance();
      await repository.updateStatus('one', ReadingStatus.finished);
      book = await repository.getBook('one');
      expect(book!.status, ReadingStatus.finished);
      expect(book.startedAt, isNot(book.finishedAt));
      expect(book.finishedAt, clock.current);

      clock.advance();
      await repository.updateStatus('one', ReadingStatus.paused);
      book = await repository.getBook('one');
      expect(book!.status, ReadingStatus.paused);
      expect(book.startedAt, isNotNull);
      expect(book.finishedAt, isNull);

      clock.advance();
      await repository.updateStatus('one', ReadingStatus.reading);
      book = await repository.getBook('one');
      expect(book!.status, ReadingStatus.reading);
    },
  );

  test('markFinished marks once and preserves timestamps', () async {
    await addBook(id: 'one', title: 'One');
    await repository.markOpened('one');
    final opened = await repository.getBook('one');
    expect(opened!.status, ReadingStatus.reading);
    final startedAt = opened.startedAt;

    clock.advance();
    await repository.markFinished('one');
    final finished = await repository.getBook('one');
    expect(finished!.status, ReadingStatus.finished);
    expect(finished.startedAt, startedAt);
    expect(finished.finishedAt, clock.current);
    expect(finished.updatedAt, clock.current);

    clock.advance();
    await repository.markFinished('one');
    final repeated = await repository.getBook('one');
    expect(repeated!.status, ReadingStatus.finished);
    expect(repeated.finishedAt, finished.finishedAt);
    expect(repeated.updatedAt, finished.updatedAt);

    await repository.markFinished('missing');
  });

  test('stores a missing page count once and keeps it stable', () async {
    await addBook(id: 'epub', title: 'EPUB', format: BookFormat.epub);

    expect(await repository.updatePageCountIfMissing('epub', 240), isTrue);
    expect((await repository.getBook('epub'))!.pageCount, 240);
    clock.advance();
    expect(await repository.updatePageCountIfMissing('epub', 300), isFalse);
    expect((await repository.getBook('epub'))!.pageCount, 240);
    expect(await repository.updatePageCountIfMissing('missing', 10), isFalse);
  });

  test('rating changes persist and update the timestamp', () async {
    await addBook(id: 'one', title: 'One');

    clock.advance();
    await repository.updateRating('one', 4);
    var book = await repository.getBook('one');
    expect(book!.rating, 4);
    expect(book.updatedAt, clock.current);

    clock.advance();
    await repository.updateRating('one', null);
    book = await repository.getBook('one');
    expect(book!.rating, isNull);
    expect(book.updatedAt, clock.current);

    expect(() => repository.updateRating('one', 6), throwsArgumentError);
  });

  test('soft delete hides the book but keeps its tombstone row', () async {
    await addBook(id: 'one', title: 'One', fileHash: 'a' * 64);
    clock.advance();
    await repository.softDelete('one');

    expect(await repository.getBook('one'), isNull);
    expect(await shelf(), isEmpty);
    expect(
      await repository.findActiveByFileIdentity('a' * 64, BookFormat.pdf),
      isNull,
    );

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(1));
    expect(rows.single.deletedAt, clock.current);
    expect(rows.single.updatedAt, clock.current);
  });

  test('duplicate lookup ignores deleted rows and finds active ones', () async {
    await addBook(id: 'one', title: 'One', fileHash: 'b' * 64);
    final active = await repository.findActiveByFileIdentity(
      'B' * 64,
      BookFormat.pdf,
    );
    expect(active?.id, 'one');

    final wrongFormat = await repository.findActiveByFileIdentity(
      'b' * 64,
      BookFormat.epub,
    );
    expect(wrongFormat, isNull);

    await repository.softDelete('one');
    expect(
      await repository.findActiveByFileIdentity('b' * 64, BookFormat.pdf),
      isNull,
    );

    await addBook(id: 'two', title: 'Two', fileHash: 'b' * 64);
    final reimported = await repository.findActiveByFileIdentity(
      'b' * 64,
      BookFormat.pdf,
    );
    expect(reimported?.id, 'two');

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(2));
    expect(rows.map((row) => row.id), containsAll(['one', 'two']));
  });

  test('a soft-deleted book never updates through the active paths', () async {
    await addBook(id: 'one', title: 'One');
    await repository.softDelete('one');
    final tombstone = (await database.select(database.books).getSingle());

    clock.advance();
    await repository.updateStatus('one', ReadingStatus.finished);
    await repository.updateRating('one', 5);
    await repository.markOpened('one');

    final unchanged = await database.select(database.books).getSingle();
    expect(unchanged.status, ReadingStatus.toRead);
    expect(unchanged.rating, isNull);
    expect(unchanged.updatedAt, tombstone.updatedAt);
    expect(unchanged.lastOpenedAt, isNull);
  });

  test('markOpened moves to_read and paused books to reading', () async {
    await addBook(id: 'one', title: 'One');
    clock.advance();
    await repository.markOpened('one');

    var book = await repository.getBook('one');
    expect(book!.status, ReadingStatus.reading);
    expect(book.startedAt, clock.current);
    expect(book.lastOpenedAt, clock.current);
    expect(book.updatedAt, clock.current);

    final startedAt = book.startedAt;
    final firstUpdatedAt = book.updatedAt;
    clock.advance();
    await repository.markOpened('one');
    book = await repository.getBook('one');
    expect(book!.status, ReadingStatus.reading);
    expect(book.startedAt, startedAt);
    expect(book.updatedAt, firstUpdatedAt);
    expect(book.lastOpenedAt, clock.current);

    await repository.updateStatus('one', ReadingStatus.paused);
    final pausedUpdatedAt = (await repository.getBook('one'))!.updatedAt;
    clock.advance();
    await repository.markOpened('one');
    book = await repository.getBook('one');
    expect(book!.status, ReadingStatus.reading);
    expect(book.startedAt, startedAt);
    expect(book.updatedAt, clock.current);
    expect(book.updatedAt, isNot(pausedUpdatedAt));
    expect(book.lastOpenedAt, clock.current);
  });

  test(
    'markOpened does not change finished books and reopens abandoned ones',
    () async {
      await addBook(id: 'done', title: 'Done', status: ReadingStatus.finished);
      await addBook(id: 'gone', title: 'Gone', status: ReadingStatus.abandoned);
      final doneBefore = await repository.getBook('done');

      clock.advance();
      await repository.markOpened('done');
      await repository.markOpened('gone');
      await repository.markOpened('missing');

      final done = await repository.getBook('done');
      final gone = await repository.getBook('gone');
      expect(done!.status, ReadingStatus.finished);
      expect(done.updatedAt, doneBefore!.updatedAt);
      expect(done.lastOpenedAt, clock.current);
      expect(gone!.status, ReadingStatus.reading);
      expect(gone.updatedAt, clock.current);
      expect(gone.lastOpenedAt, clock.current);
    },
  );

  test('automatically pauses and abandons inactive books', () async {
    final now = clock.current;
    Future<void> addWithInactivity({
      required String id,
      required ReadingStatus status,
      required Duration ago,
    }) async {
      await addBook(id: id, title: id, status: status);
      final opened = now.subtract(ago);
      await (database.update(
        database.books,
      )..where((book) => book.id.equals(id))).write(
        BooksCompanion(lastOpenedAt: Value(opened), updatedAt: Value(opened)),
      );
    }

    await addWithInactivity(
      id: 'recent',
      status: ReadingStatus.reading,
      ago: const Duration(days: 5),
    );
    await addWithInactivity(
      id: 'paused-15d',
      status: ReadingStatus.reading,
      ago: const Duration(days: 15),
    );
    await addWithInactivity(
      id: 'abandoned-41d',
      status: ReadingStatus.reading,
      ago: const Duration(days: 41),
    );
    await addWithInactivity(
      id: 'manual-paused',
      status: ReadingStatus.paused,
      ago: const Duration(days: 10),
    );
    await addWithInactivity(
      id: 'old-paused',
      status: ReadingStatus.paused,
      ago: const Duration(days: 45),
    );
    await addWithInactivity(
      id: 'unread',
      status: ReadingStatus.toRead,
      ago: const Duration(days: 60),
    );
    await addWithInactivity(
      id: 'done',
      status: ReadingStatus.finished,
      ago: const Duration(days: 60),
    );

    expect(
      (await repository.getBook('paused-15d'))!.status,
      ReadingStatus.paused,
    );
    expect(
      (await repository.getBook('abandoned-41d'))!.status,
      ReadingStatus.abandoned,
    );

    await repository.syncAutomaticStatuses();

    final rows = await database.select(database.books).get();
    final statuses = {for (final row in rows) row.id: row.status};
    expect(statuses['recent'], ReadingStatus.reading);
    expect(statuses['paused-15d'], ReadingStatus.paused);
    expect(statuses['abandoned-41d'], ReadingStatus.abandoned);
    expect(statuses['manual-paused'], ReadingStatus.paused);
    expect(statuses['old-paused'], ReadingStatus.abandoned);
    expect(statuses['unread'], ReadingStatus.toRead);
    expect(statuses['done'], ReadingStatus.finished);
  });

  test(
    'watchLastOpenedBook returns the latest active book with authors',
    () async {
      expect(await repository.watchLastOpenedBook().first, isNull);

      await addBook(
        id: 'first',
        title: 'First',
        authors: ['Ada Lovelace', 'Grace Hopper'],
      );
      clock.advance(const Duration(minutes: 5));
      await addBook(id: 'second', title: 'Second', authors: ['Neil Gaiman']);
      clock.advance(const Duration(minutes: 5));
      await repository.markOpened('first');

      var latest = await repository.watchLastOpenedBook().first;
      expect(latest!.id, 'first');
      expect(latest.authors, ['Ada Lovelace', 'Grace Hopper']);

      clock.advance(const Duration(minutes: 5));
      await repository.markOpened('second');
      latest = await repository.watchLastOpenedBook().first;
      expect(latest!.id, 'second');
      expect(latest.authors, ['Neil Gaiman']);

      await repository.softDelete('second');
      latest = await repository.watchLastOpenedBook().first;
      expect(latest!.id, 'first');
    },
  );
}
