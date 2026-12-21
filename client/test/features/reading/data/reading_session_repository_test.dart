import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_preferences_repository.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/domain/reading_session.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late BookRepository books;
  late ReaderRepository reader;
  late ReadingSessionRepository sessions;

  setUp(() {
    database = openTestDatabase();
    clock = TestClock();
    books = BookRepository(database, clock: clock.call);
    reader = ReaderRepository(database, clock: clock.call);
    sessions = ReadingSessionRepository(database, clock: clock.call);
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

  final uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  PdfLocator locator({int page = 1}) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: 1);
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

  group('domain record', () {
    test('rejects reversed segments and negative durations', () {
      final start = DateTime.utc(2026, 1, 1, 10);
      expect(
        () => ReadingSession(
          id: 'id',
          bookId: 'book',
          startedAt: start,
          endedAt: start.subtract(const Duration(seconds: 1)),
          durationSeconds: 1,
          createdAt: start,
          updatedAt: start,
        ),
        throwsArgumentError,
      );
      expect(
        () => ReadingSession(
          id: 'id',
          bookId: 'book',
          startedAt: start,
          endedAt: start.add(const Duration(seconds: 1)),
          durationSeconds: -1,
          createdAt: start,
          updatedAt: start,
        ),
        throwsArgumentError,
      );
    });

    test('compares values and formats a short description', () {
      final start = DateTime.utc(2026, 1, 1, 10);
      final end = start.add(const Duration(seconds: 30));
      ReadingSession make() => ReadingSession(
        id: 'session',
        bookId: 'book',
        startedAt: start,
        endedAt: end,
        durationSeconds: 30,
        createdAt: start,
        updatedAt: start,
      );

      expect(make(), make());
      expect(make().hashCode, make().hashCode);
      expect(make().toString(), contains('session'));
      expect(make().toString(), contains('durationSeconds: 30'));
    });
  });

  group('recording segments', () {
    test(
      'stores one segment with generated identity and clock timestamps',
      () async {
        await addBook('book');
        final start = DateTime.utc(2026, 2, 3, 4, 5, 6);
        final end = start.add(const Duration(seconds: 95));

        final recorded = await sessions.recordSegment(
          bookId: 'book',
          startedAt: start,
          endedAt: end,
        );

        expect(recorded, hasLength(1));
        final session = recorded.single;
        expect(session.id, matches(uuidV4));
        expect(session.bookId, 'book');
        expect(session.startedAt, start);
        expect(session.startedAt.isUtc, isTrue);
        expect(session.endedAt, end);
        expect(session.endedAt.isUtc, isTrue);
        expect(session.durationSeconds, 95);
        expect(session.createdAt, clock.current);
        expect(session.createdAt.isUtc, isTrue);
        expect(session.updatedAt, clock.current);
        expect(session.deviceId, isNull);
        expect(session.deletedAt, isNull);

        expect(await sessions.getSessions(bookId: 'book'), [session]);
        final row = await database
            .select(database.readingSessionEntries)
            .getSingle();
        expect(row.id, session.id);
        expect(row.durationSeconds, 95);
        expect(row.deviceId, isNull);
        expect(row.deletedAt, isNull);
      },
    );

    test('normalizes non-UTC inputs to UTC', () async {
      await addBook('book');
      final startLocal = DateTime(2026, 2, 3, 9);
      final endLocal = startLocal.add(const Duration(minutes: 5));

      final session = (await sessions.recordSegment(
        bookId: 'book',
        startedAt: startLocal,
        endedAt: endLocal,
      )).single;

      expect(session.startedAt, startLocal.toUtc());
      expect(session.startedAt.isUtc, isTrue);
      expect(session.endedAt, endLocal.toUtc());
      expect(session.endedAt.isUtc, isTrue);
    });

    test(
      'equal timestamps write nothing and reversed timestamps throw',
      () async {
        await addBook('book');
        final at = DateTime.utc(2026, 2, 3, 4);

        expect(
          await sessions.recordSegment(
            bookId: 'book',
            startedAt: at,
            endedAt: at,
          ),
          isEmpty,
        );
        await expectLater(
          sessions.recordSegment(
            bookId: 'book',
            startedAt: at,
            endedAt: at.subtract(const Duration(seconds: 1)),
          ),
          throwsArgumentError,
        );
        expect(
          await database.select(database.readingSessionEntries).get(),
          isEmpty,
        );
      },
    );

    test('drops sub-second segments and floors fractional seconds', () async {
      await addBook('book');
      final start = DateTime.utc(2026, 2, 3, 4);

      expect(
        await sessions.recordSegment(
          bookId: 'book',
          startedAt: start,
          endedAt: start.add(const Duration(milliseconds: 900)),
        ),
        isEmpty,
      );

      final recorded = await sessions.recordSegment(
        bookId: 'book',
        startedAt: start.add(const Duration(milliseconds: 750)),
        endedAt: start.add(const Duration(seconds: 6, milliseconds: 900)),
      );
      expect(recorded.single.durationSeconds, 6);
      expect(await sessions.getSessions(), hasLength(1));
    });

    test('splits a segment at local calendar midnights', () async {
      await addBook('book');
      final startLocal = DateTime(2026, 1, 15, 23, 50);
      final midnightLocal = DateTime(2026, 1, 16);
      final endLocal = DateTime(2026, 1, 16, 0, 10, 30);
      final firstExpected = midnightLocal.difference(startLocal).inSeconds;
      final secondExpected = endLocal.difference(midnightLocal).inSeconds;

      final recorded = await sessions.recordSegment(
        bookId: 'book',
        startedAt: startLocal,
        endedAt: endLocal,
      );

      expect(recorded, hasLength(2));
      expect(recorded[0].startedAt, startLocal.toUtc());
      expect(recorded[0].endedAt, midnightLocal.toUtc());
      expect(recorded[0].durationSeconds, firstExpected);
      expect(recorded[1].startedAt, midnightLocal.toUtc());
      expect(recorded[1].endedAt, endLocal.toUtc());
      expect(recorded[1].durationSeconds, secondExpected);
      expect(recorded[0].id, isNot(recorded[1].id));
      expect(await sessions.getSessions(bookId: 'book'), recorded);
    });

    test('splits a multi-day segment into one row per local day', () async {
      await addBook('book');
      final startLocal = DateTime(2026, 4, 10, 22);
      final endLocal = DateTime(2026, 4, 12, 3);
      final secondMidnight = DateTime(2026, 4, 11);
      final thirdMidnight = DateTime(2026, 4, 12);

      final recorded = await sessions.recordSegment(
        bookId: 'book',
        startedAt: startLocal,
        endedAt: endLocal,
      );

      expect(recorded, hasLength(3));
      expect(recorded[0].startedAt, startLocal.toUtc());
      expect(recorded[0].endedAt, secondMidnight.toUtc());
      expect(recorded[1].startedAt, secondMidnight.toUtc());
      expect(recorded[1].endedAt, thirdMidnight.toUtc());
      expect(recorded[2].startedAt, thirdMidnight.toUtc());
      expect(recorded[2].endedAt, endLocal.toUtc());
      expect(
        recorded[1].durationSeconds,
        thirdMidnight.difference(secondMidnight).inSeconds,
      );
    });

    test('fails and writes nothing when the book does not exist', () async {
      final start = DateTime.utc(2026, 2, 3, 4);
      await expectLater(
        sessions.recordSegment(
          bookId: 'missing',
          startedAt: start,
          endedAt: start.add(const Duration(seconds: 30)),
        ),
        throwsA(isA<Object>()),
      );
      expect(
        await database.select(database.readingSessionEntries).get(),
        isEmpty,
      );
    });
  });

  group('reading sessions', () {
    test('orders sessions and filters by book', () async {
      await addBook('b1');
      await addBook('b2');
      final base = DateTime.utc(2026, 2, 3, 8);

      final earliest = await sessions.recordSegment(
        bookId: 'b2',
        startedAt: base,
        endedAt: base.add(const Duration(minutes: 5)),
      );
      final middle = await sessions.recordSegment(
        bookId: 'b1',
        startedAt: base.add(const Duration(hours: 1)),
        endedAt: base.add(const Duration(hours: 1, minutes: 5)),
      );
      final latest = await sessions.recordSegment(
        bookId: 'b1',
        startedAt: base.add(const Duration(hours: 2)),
        endedAt: base.add(const Duration(hours: 2, minutes: 5)),
      );

      final all = await sessions.getSessions();
      expect(all.map((session) => session.id), [
        earliest.single.id,
        middle.single.id,
        latest.single.id,
      ]);
      final onlyB1 = await sessions.getSessions(bookId: 'b1');
      expect(onlyB1.map((session) => session.id), [
        middle.single.id,
        latest.single.id,
      ]);
      final watched = await sessions.watchSessions(bookId: 'b1').first;
      expect(watched.map((session) => session.id), [
        middle.single.id,
        latest.single.id,
      ]);
    });

    test('excludes tombstoned sessions from active reads', () async {
      await addBook('book');
      final start = DateTime.utc(2026, 2, 3, 8);
      final recorded = (await sessions.recordSegment(
        bookId: 'book',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 5)),
      )).single;

      await (database.update(
        database.readingSessionEntries,
      )..where((row) => row.id.equals(recorded.id))).write(
        ReadingSessionEntriesCompanion(
          deletedAt: Value(clock.current),
          updatedAt: Value(clock.current),
        ),
      );

      expect(await sessions.getSessions(), isEmpty);
      expect(await sessions.watchSessions(bookId: 'book').first, isEmpty);
      final rows = await database.select(database.readingSessionEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.deletedAt, clock.current);
    });

    test(
      'sessions persist across closing and reopening a file database',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'wise_sessions_file_',
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = File(p.join(directory.path, 'wise.sqlite'));

        var db = AppDatabase(NativeDatabase(file));
        final bookRepository = BookRepository(db, clock: clock.call);
        await bookRepository.insertImportedBook(
          id: 'book',
          title: 'Persistent sessions',
          format: BookFormat.pdf,
          fileHash: 'c' * 64,
          fileSize: 10,
          filePath: 'books/book.pdf',
        );
        final repository = ReadingSessionRepository(db, clock: clock.call);
        final recorded = (await repository.recordSegment(
          bookId: 'book',
          startedAt: DateTime.utc(2026, 2, 3, 8),
          endedAt: DateTime.utc(2026, 2, 3, 8, 12),
        )).single;
        await db.close();

        db = AppDatabase(NativeDatabase(file));
        addTearDown(db.close);
        final reopened = ReadingSessionRepository(db, clock: clock.call);
        final loaded = await reopened.getSessions(bookId: 'book');
        expect(loaded, [recorded]);
      },
    );
  });

  group('schema and migrations', () {
    test('opens at schema version 5 with session table and indexes', () async {
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 5);

      final tables = await database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('reading_sessions', 'app_settings')",
          )
          .get();
      expect(tables, hasLength(2));

      final indexes = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final names = indexes.map((row) => row.data['name'] as String).toSet();
      expect(
        names,
        containsAll(['reading_sessions_book', 'reading_sessions_started']),
      );
    });

    test(
      'a version 3 database upgrades to the current schema without losing rows',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'wise_sessions_migration_',
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = File(p.join(directory.path, 'wise.sqlite'));

        final before = AppDatabase(NativeDatabase(file));
        final bookRepository = BookRepository(before, clock: clock.call);
        final readerRepository = ReaderRepository(before, clock: clock.call);
        await bookRepository.insertImportedBook(
          id: 'book',
          title: 'Kept title',
          authors: const ['Kept author'],
          format: BookFormat.epub,
          fileHash: 'd' * 64,
          fileSize: 10,
          filePath: 'books/book.epub',
        );
        await readerRepository.saveProgress(
          bookId: 'book',
          locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
          percent: 0.25,
        );
        await readerRepository.addBookmark(
          bookId: 'book',
          locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/4)', chapterIndex: 0),
        );
        await readerRepository.addHighlights(
          bookId: 'book',
          drafts: [
            HighlightDraft(
              locator: EpubLocator(
                cfi: 'epubcfi(/6/2!/4/6)',
                cfiRange: 'epubcfi(/6/2!/4/6,/1:0,/1:4)',
                chapterIndex: 0,
              ),
              color: HighlightColor.blue,
              text: 'text',
            ),
          ],
        );
        await ReaderPreferencesRepository(before, clock: clock.call).save(
          ReaderPreferences(
            fontSize: 21,
            lineHeight: 1.7,
            margin: ReaderMargin.wide,
            theme: ReaderTheme.sepia,
          ),
        );
        await before.customStatement('DROP TABLE reading_sessions');
        await before.customStatement('DROP TABLE app_settings');
        await before.customStatement('PRAGMA user_version = 3');
        await before.close();

        final migrated = AppDatabase(NativeDatabase(file));
        addTearDown(migrated.close);
        final version = await migrated
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.data.values.first, 5);
        final tables = await migrated
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('reading_sessions', 'app_settings')",
            )
            .get();
        expect(tables, hasLength(2));
        final indexes = await migrated
            .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
            .get();
        final indexNames = indexes
            .map((row) => row.data['name'] as String)
            .toSet();
        expect(
          indexNames,
          containsAll(['reading_sessions_book', 'reading_sessions_started']),
        );

        final book = await BookRepository(
          migrated,
          clock: clock.call,
        ).getBook('book');
        expect(book?.title, 'Kept title');
        expect(book?.authors.single.name, 'Kept author');
        final newReader = ReaderRepository(migrated, clock: clock.call);
        expect((await newReader.getProgress('book'))?.percent, 0.25);
        expect(await newReader.watchBookmarks('book').first, hasLength(1));
        expect(await newReader.watchHighlights('book').first, hasLength(1));
        expect(
          await ReaderPreferencesRepository(
            migrated,
            clock: clock.call,
          ).getOrDefault(),
          ReaderPreferences(
            fontSize: 21,
            lineHeight: 1.7,
            margin: ReaderMargin.wide,
            theme: ReaderTheme.sepia,
          ),
        );
        final newSessions = await ReadingSessionRepository(
          migrated,
          clock: clock.call,
        ).getSessions();
        expect(newSessions, isEmpty);
      },
    );
  });

  test(
    'book removal tombstones reader rows and keeps session history',
    () async {
      await addBook('book');
      final start = DateTime.utc(2026, 2, 3, 8);
      final session = (await sessions.recordSegment(
        bookId: 'book',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 10)),
      )).single;
      await reader.saveProgress(
        bookId: 'book',
        locator: locator(page: 2),
        percent: 0.3,
      );
      await reader.addBookmark(bookId: 'book', locator: locator(page: 2));
      await reader.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: highlightLocator(page: 2),
            color: HighlightColor.yellow,
          ),
        ],
      );

      clock.advance();
      await books.softDelete('book');

      expect(await reader.getProgress('book'), isNull);
      expect(await reader.watchBookmarks('book').first, isEmpty);
      expect(await reader.watchHighlights('book').first, isEmpty);
      expect(await sessions.getSessions(bookId: 'book'), [session]);

      final progressRows = await database
          .select(database.readingProgressEntries)
          .get();
      final bookmarkRows = await database
          .select(database.bookmarkEntries)
          .get();
      final highlightRows = await database
          .select(database.highlightEntries)
          .get();
      final sessionRows = await database
          .select(database.readingSessionEntries)
          .get();
      expect(progressRows.single.deletedAt, clock.current);
      expect(bookmarkRows.single.deletedAt, clock.current);
      expect(highlightRows.single.deletedAt, clock.current);
      expect(sessionRows.single.deletedAt, isNull);
      expect(sessionRows.single.updatedAt, session.updatedAt);
    },
  );

  test(
    'book removal keeps session rows in a file database across reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'wise_sessions_removal_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File(p.join(directory.path, 'wise.sqlite'));

      var db = AppDatabase(NativeDatabase(file));
      final bookRepository = BookRepository(db, clock: clock.call);
      final readerRepository = ReaderRepository(db, clock: clock.call);
      final sessionRepository = ReadingSessionRepository(db, clock: clock.call);
      await bookRepository.insertImportedBook(
        id: 'book',
        title: 'Removed book',
        format: BookFormat.pdf,
        fileHash: 'e' * 64,
        fileSize: 10,
        filePath: 'books/book.pdf',
      );
      final start = DateTime.utc(2026, 2, 3, 8);
      final session = (await sessionRepository.recordSegment(
        bookId: 'book',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 10)),
      )).single;
      await readerRepository.saveProgress(
        bookId: 'book',
        locator: locator(page: 2),
        percent: 0.3,
      );
      await readerRepository.addBookmark(
        bookId: 'book',
        locator: locator(page: 2),
      );
      await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: highlightLocator(page: 2),
            color: HighlightColor.yellow,
          ),
        ],
      );
      clock.advance();
      await bookRepository.softDelete('book');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect(
        await ReadingSessionRepository(
          db,
          clock: clock.call,
        ).getSessions(bookId: 'book'),
        [session],
      );
      final reopenedReader = ReaderRepository(db, clock: clock.call);
      expect(await reopenedReader.getProgress('book'), isNull);
      expect(await reopenedReader.watchBookmarks('book').first, isEmpty);
      expect(await reopenedReader.watchHighlights('book').first, isEmpty);
      final book = await BookRepository(db, clock: clock.call).getBook('book');
      expect(book, isNull);
    },
  );
}
