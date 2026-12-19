import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late BookRepository books;
  late ReaderRepository reader;

  setUp(() {
    database = openTestDatabase();
    clock = TestClock();
    books = BookRepository(database, clock: clock.call);
    reader = ReaderRepository(database, clock: clock.call);
  });

  tearDown(() => database.close());

  Future<void> addBook(String id) {
    return books.insertImportedBook(
      id: id,
      title: 'Book $id',
      format: BookFormat.pdf,
      fileHash: id.padRight(64, '0').substring(0, 64),
      fileSize: 100,
      filePath: 'books/$id.pdf',
    );
  }

  PdfLocator locator({int page = 1, double zoom = 1}) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: zoom);
  }

  PdfLocator highlightLocator({int page = 1}) {
    return PdfLocator(
      page: page,
      offsetX: 0.1,
      offsetY: 0.2,
      zoom: 1,
      rects: [NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.04)],
    );
  }

  group('progress', () {
    test('creates a row, clamps percent and updates the same row', () async {
      await addBook('b1');

      await reader.saveProgress(
        bookId: 'b1',
        locator: locator(page: 4, zoom: 1.5),
        percent: 1.4,
      );
      final first = await reader.getProgress('b1');
      expect(first, isNotNull);
      expect(first!.percent, 1);
      expect(first.locator, locator(page: 4, zoom: 1.5));
      expect(first.createdAt, clock.current);
      expect(first.updatedAt, clock.current);
      expect(first.deletedAt, isNull);

      clock.advance();
      await reader.saveProgress(
        bookId: 'b1',
        locator: locator(page: 6),
        percent: -0.2,
      );
      final second = await reader.getProgress('b1');
      expect(second!.id, first.id);
      expect(second.createdAt, first.createdAt);
      expect(second.updatedAt, clock.current);
      expect(second.percent, 0);
      expect(second.locator, locator(page: 6));

      final rows = await database.select(database.readingProgressEntries).get();
      expect(rows, hasLength(1));
    });

    test('revives a tombstoned row with the same identifier', () async {
      await addBook('b1');
      await reader.saveProgress(bookId: 'b1', locator: locator(), percent: 0.2);
      final first = await reader.getProgress('b1');

      await (database.update(
        database.readingProgressEntries,
      )..where((row) => row.id.equals(first!.id))).write(
        ReadingProgressEntriesCompanion(
          deletedAt: Value(clock.current),
          updatedAt: Value(clock.current),
        ),
      );
      expect(await reader.getProgress('b1'), isNull);

      clock.advance();
      await reader.saveProgress(
        bookId: 'b1',
        locator: locator(page: 2),
        percent: 0.4,
      );
      final revived = await reader.getProgress('b1');
      expect(revived!.id, first!.id);
      expect(revived.deletedAt, isNull);
      expect(revived.locator, locator(page: 2));
      final rows = await database.select(database.readingProgressEntries).get();
      expect(rows, hasLength(1));
    });

    test('watchProgress emits saved values', () async {
      await addBook('b1');
      final stream = reader.watchProgress('b1');
      expect(await stream.first, isNull);

      await reader.saveProgress(
        bookId: 'b1',
        locator: locator(page: 2),
        percent: 0.5,
      );
      final current = await stream.first;
      expect(current!.locator, locator(page: 2));
    });
  });

  group('bookmarks', () {
    test('adds, orders and filters bookmarks by sort index', () async {
      await addBook('b1');
      final later = await reader.addBookmark(
        bookId: 'b1',
        locator: locator(page: 5),
      );
      clock.advance();
      final earlier = await reader.addBookmark(
        bookId: 'b1',
        locator: locator(page: 2),
        label: '  Chapter two  ',
      );

      final bookmarks = await reader.watchBookmarks('b1').first;
      expect(bookmarks.map((b) => b.id), [earlier.id, later.id]);
      expect(bookmarks.last.label, isNull);
      expect(bookmarks.first.label, 'Chapter two');
      expect(bookmarks.first.sortIndex, 2);
      expect(bookmarks.first.createdAt, clock.current);
    });

    test(
      'updates a label, stores empty as null and updates updatedAt',
      () async {
        await addBook('b1');
        final bookmark = await reader.addBookmark(
          bookId: 'b1',
          locator: locator(page: 3),
          label: 'Start',
        );

        clock.advance();
        await reader.updateBookmarkLabel(bookmark.id, '  Renamed  ');
        var current = (await reader.watchBookmarks('b1').first).single;
        expect(current.label, 'Renamed');
        expect(current.updatedAt, clock.current);
        expect(current.createdAt, bookmark.createdAt);
        expect(current.locator, bookmark.locator);

        clock.advance();
        await reader.updateBookmarkLabel(bookmark.id, '   ');
        current = (await reader.watchBookmarks('b1').first).single;
        expect(current.label, isNull);

        await reader.updateBookmarkLabel('missing', 'nothing');
        await reader.deleteBookmark('missing');
      },
    );

    test('soft-deletes bookmarks and keeps the row', () async {
      await addBook('b1');
      final bookmark = await reader.addBookmark(
        bookId: 'b1',
        locator: locator(page: 3),
      );
      clock.advance();
      await reader.deleteBookmark(bookmark.id);

      expect(await reader.watchBookmarks('b1').first, isEmpty);
      final rows = await database.select(database.bookmarkEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.deletedAt, clock.current);
      expect(rows.single.updatedAt, clock.current);
    });
  });

  group('highlights', () {
    test(
      'adds drafts in one call, ignores empty drafts and orders them',
      () async {
        await addBook('b1');
        final added = await reader.addHighlights(
          bookId: 'b1',
          drafts: [
            HighlightDraft(
              locator: highlightLocator(page: 4),
              color: HighlightColor.blue,
              text: 'later page',
              note: '  a note  ',
            ),
            HighlightDraft(
              locator: locator(page: 2),
              color: HighlightColor.yellow,
              text: 'no rects',
            ),
            HighlightDraft(
              locator: highlightLocator(page: 2),
              color: HighlightColor.pink,
              text: 'earlier page',
            ),
          ],
        );

        expect(added, hasLength(2));
        final highlights = await reader.watchHighlights('b1').first;
        expect(highlights.map((h) => h.sortIndex), [2, 4]);
        expect(highlights.first.color, HighlightColor.pink);
        expect(highlights.last.note, 'a note');
        expect(highlights.last.text, 'later page');
        expect(highlights.last.createdAt, clock.current);

        final rows = await database.select(database.highlightEntries).get();
        final colors = await database
            .customSelect('SELECT color FROM highlights ORDER BY sort_index')
            .get();
        expect(rows, hasLength(2));
        expect(colors.map((row) => row.data['color']), ['pink', 'blue']);
      },
    );

    test('updates color and note without changing locator or text', () async {
      await addBook('b1');
      final highlight = (await reader.addHighlights(
        bookId: 'b1',
        drafts: [
          HighlightDraft(
            locator: highlightLocator(page: 2),
            color: HighlightColor.yellow,
            text: 'original',
            note: 'old note',
          ),
        ],
      )).single;

      clock.advance();
      await reader.updateHighlight(
        id: highlight.id,
        color: HighlightColor.green,
        note: '  new note  ',
      );
      var current = (await reader.watchHighlights('b1').first).single;
      expect(current.color, HighlightColor.green);
      expect(current.note, 'new note');
      expect(current.text, 'original');
      expect(current.locator, highlight.locator);
      expect(current.updatedAt, clock.current);
      expect(current.createdAt, highlight.createdAt);

      await reader.updateHighlight(
        id: highlight.id,
        color: HighlightColor.green,
        note: '   ',
      );
      current = (await reader.watchHighlights('b1').first).single;
      expect(current.note, isNull);

      await reader.updateHighlight(
        id: 'missing',
        color: HighlightColor.blue,
        note: null,
      );
      await reader.deleteHighlight('missing');
    });

    test('soft-deletes highlights and keeps the row', () async {
      await addBook('b1');
      final highlight = (await reader.addHighlights(
        bookId: 'b1',
        drafts: [
          HighlightDraft(
            locator: highlightLocator(page: 2),
            color: HighlightColor.yellow,
          ),
        ],
      )).single;
      clock.advance();
      await reader.deleteHighlight(highlight.id);

      expect(await reader.watchHighlights('b1').first, isEmpty);
      final rows = await database.select(database.highlightEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.deletedAt, clock.current);
      expect(rows.single.updatedAt, clock.current);
    });
  });

  test('book removal tombstones reader rows in the same transaction', () async {
    await addBook('b1');
    await reader.saveProgress(
      bookId: 'b1',
      locator: locator(page: 2),
      percent: 0.3,
    );
    await reader.addBookmark(bookId: 'b1', locator: locator(page: 2));
    await reader.addHighlights(
      bookId: 'b1',
      drafts: [
        HighlightDraft(
          locator: highlightLocator(page: 2),
          color: HighlightColor.yellow,
        ),
      ],
    );

    clock.advance();
    await books.softDelete('b1');

    expect(await reader.getProgress('b1'), isNull);
    expect(await reader.watchBookmarks('b1').first, isEmpty);
    expect(await reader.watchHighlights('b1').first, isEmpty);

    final progressRows = await database
        .select(database.readingProgressEntries)
        .get();
    final bookmarkRows = await database.select(database.bookmarkEntries).get();
    final highlightRows = await database
        .select(database.highlightEntries)
        .get();
    expect(progressRows.single.deletedAt, clock.current);
    expect(bookmarkRows.single.deletedAt, clock.current);
    expect(highlightRows.single.deletedAt, clock.current);
    expect(await books.getBook('b1'), isNull);
  });

  test(
    'a version 1 database upgrades to the current schema without losing books',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'wise_migration_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/wise.sqlite');

      final executor = NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 0) return;
          raw.execute('''
          CREATE TABLE books (
            id TEXT NOT NULL PRIMARY KEY,
            title TEXT NOT NULL,
            subtitle TEXT NULL,
            description TEXT NULL,
            format TEXT NOT NULL,
            file_hash TEXT NOT NULL,
            file_size INTEGER NOT NULL,
            page_count INTEGER NULL,
            word_count INTEGER NULL,
            status TEXT NOT NULL DEFAULT 'to_read',
            rating INTEGER NULL,
            started_at TEXT NULL,
            finished_at TEXT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT NULL,
            file_path TEXT NOT NULL,
            cover_path TEXT NULL,
            imported_at TEXT NOT NULL,
            last_opened_at TEXT NULL
          )
        ''');
          raw.execute('''
          CREATE TABLE authors (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL,
            sort_name TEXT NULL,
            bio TEXT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT NULL
          )
        ''');
          raw.execute('''
          CREATE TABLE book_authors (
            book_id TEXT NOT NULL REFERENCES books(id),
            author_id TEXT NOT NULL REFERENCES authors(id),
            position INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (book_id, author_id)
          )
        ''');
          raw.execute('CREATE INDEX books_status ON books (status)');
          raw.execute('CREATE INDEX books_title ON books (title)');
          raw.execute(
            'CREATE INDEX books_file_identity ON books (file_hash, format)',
          );
          raw.execute(
            'CREATE INDEX book_authors_author_id ON book_authors (author_id)',
          );
          raw.execute('''
          INSERT INTO books (
            id, title, format, file_hash, file_size, status,
            created_at, updated_at, file_path, imported_at
          ) VALUES (
            'old-book', 'Old Book', 'pdf', '${'a' * 64}', 10, 'reading',
            '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z',
            'books/old.pdf', '2026-01-01T00:00:00.000Z'
          )
        ''');
          raw.userVersion = 1;
        },
      );

      final migrated = AppDatabase(executor);
      addTearDown(migrated.close);

      final book = await migrated.select(migrated.books).getSingle();
      expect(book.id, 'old-book');
      expect(book.title, 'Old Book');

      final tables = await migrated
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
          )
          .get();
      final names = tables.map((row) => row.data['name'] as String).toSet();
      expect(
        names,
        containsAll([
          'reading_progress',
          'bookmarks',
          'highlights',
          'reader_preferences',
          'reading_sessions',
          'app_settings',
        ]),
      );

      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 5);

      final indexes = await migrated
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final indexNames = indexes
          .map((row) => row.data['name'] as String)
          .toSet();
      expect(
        indexNames,
        containsAll([
          'reading_progress_book',
          'bookmarks_book',
          'bookmarks_book_sort',
          'highlights_book',
          'highlights_book_sort',
          'reading_sessions_book',
          'reading_sessions_started',
        ]),
      );
    },
  );
}
