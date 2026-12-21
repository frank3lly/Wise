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
import 'package:wise/features/settings/data/app_settings_repository.dart';
import 'package:wise/features/settings/domain/app_settings.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late AppSettingsRepository repository;

  setUp(() {
    database = openTestDatabase();
    clock = TestClock();
    repository = AppSettingsRepository(database, clock: clock.call);
  });

  tearDown(() => database.close());

  test('returns defaults and no stored row when absent', () async {
    expect(await repository.get(), AppSettings.defaults);
    expect(await repository.watch().first, AppSettings.defaults);
    expect(await database.select(database.appSettingsEntries).get(), isEmpty);

    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data.values.first, 5);
    final table = await database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'app_settings'",
        )
        .get();
    expect(table, hasLength(1));
  });

  test('saves normalized address, updates updatedAt and reloads it', () async {
    await repository.saveServerUrl('  HTTPS://Wise.OnRender.COM/  ');

    expect(
      await repository.get(),
      const AppSettings(serverUrl: 'https://wise.onrender.com'),
    );
    expect(
      await repository.watch().first,
      const AppSettings(serverUrl: 'https://wise.onrender.com'),
    );
    final rows = await database.select(database.appSettingsEntries).get();
    expect(rows, hasLength(1));
    expect(rows.single.id, 1);
    expect(rows.single.serverUrl, 'https://wise.onrender.com');
    expect(rows.single.updatedAt, clock.current);

    clock.advance();
    await repository.saveServerUrl('http://localhost:3000/api/');
    expect(
      await repository.get(),
      const AppSettings(serverUrl: 'http://localhost:3000/api'),
    );
    final updatedRows = await database
        .select(database.appSettingsEntries)
        .get();
    expect(updatedRows, hasLength(1));
    expect(updatedRows.single.serverUrl, 'http://localhost:3000/api');
    expect(updatedRows.single.updatedAt, clock.current);
  });

  test('saves null and whitespace as local-only mode', () async {
    await repository.saveServerUrl('https://wise.onrender.com');
    await repository.saveServerUrl('   ');
    expect(await repository.get(), AppSettings.defaults);
    expect(await repository.watch().first, AppSettings.defaults);
    var row = await database.select(database.appSettingsEntries).getSingle();
    expect(row.id, 1);
    expect(row.serverUrl, isNull);

    await repository.saveServerUrl('https://wise.onrender.com');
    await repository.saveServerUrl(null);
    expect(await repository.get(), AppSettings.defaults);
    row = await database.select(database.appSettingsEntries).getSingle();
    expect(row.serverUrl, isNull);
  });

  test(
    'rejects invalid input without writing or changing the stored row',
    () async {
      await expectLater(
        repository.saveServerUrl('ftp://wise.onrender.com'),
        throwsFormatException,
      );
      expect(await database.select(database.appSettingsEntries).get(), isEmpty);

      await repository.saveServerUrl('https://wise.onrender.com');
      final before = await database
          .select(database.appSettingsEntries)
          .getSingle();
      clock.advance();
      for (final invalid in [
        'https://example.com?query=1',
        'https://user:pass@example.com',
        'https://example.com:99999',
        'https://exa mple.com',
        'not a url',
      ]) {
        await expectLater(
          repository.saveServerUrl(invalid),
          throwsFormatException,
        );
      }
      expect(
        await repository.get(),
        const AppSettings(serverUrl: 'https://wise.onrender.com'),
      );
      final after = await database
          .select(database.appSettingsEntries)
          .getSingle();
      expect(after.serverUrl, before.serverUrl);
      expect(after.updatedAt, before.updatedAt);
      expect(clock.current.isAfter(before.updatedAt), isTrue);
    },
  );

  test('throws FormatException when a stored address is invalid', () async {
    await database
        .into(database.appSettingsEntries)
        .insert(
          AppSettingsEntriesCompanion.insert(
            id: const Value(1),
            serverUrl: const Value('not a valid address'),
            updatedAt: clock.current,
          ),
        );

    await expectLater(repository.get(), throwsFormatException);
    await expectLater(repository.watch().first, throwsFormatException);
  });

  test('persists across closing and reopening a file database', () async {
    final directory = await Directory.systemTemp.createTemp(
      'wise_settings_file_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'wise.sqlite'));

    var db = AppDatabase(NativeDatabase(file));
    final first = AppSettingsRepository(db, clock: clock.call);
    expect(await first.get(), AppSettings.defaults);
    expect(await db.select(db.appSettingsEntries).get(), isEmpty);
    await first.saveServerUrl('https://wise.onrender.com/api/');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final reopened = AppSettingsRepository(db, clock: clock.call);
    expect(
      await reopened.get(),
      const AppSettings(serverUrl: 'https://wise.onrender.com/api'),
    );
  });

  test('migration from version 4 to 5 preserves all data and inserts no settings row', () async {
    final directory = await Directory.systemTemp.createTemp(
      'wise_settings_migration_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'wise.sqlite'));

    final before = AppDatabase(NativeDatabase(file));
    final books = BookRepository(before, clock: clock.call);
    final reader = ReaderRepository(before, clock: clock.call);
    final sessions = ReadingSessionRepository(before, clock: clock.call);
    await books.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      authors: const ['Ada Lovelace', 'Grace Hopper'],
      subtitle: 'A kept subtitle',
      format: BookFormat.epub,
      fileHash: 'a' * 64,
      fileSize: 10,
      filePath: 'books/book.epub',
    );
    await reader.saveProgress(
      bookId: 'book',
      locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
      percent: 0.25,
    );
    await reader.addBookmark(
      bookId: 'book',
      locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/4)', chapterIndex: 0),
      label: 'Start',
    );
    await reader.addHighlights(
      bookId: 'book',
      drafts: [
        HighlightDraft(
          locator: EpubLocator(
            cfi: 'epubcfi(/6/2!/4/6)',
            cfiRange: 'epubcfi(/6/2!/4/6,/1:0,/1:4)',
            chapterIndex: 0,
          ),
          color: HighlightColor.blue,
          text: 'Hello',
          note: 'Note',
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
    final start = DateTime.utc(2026, 2, 3, 8);
    await sessions.recordSegment(
      bookId: 'book',
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 10)),
    );
    await before.customStatement('DROP TABLE app_settings');
    await before.customStatement('PRAGMA user_version = 4');
    await before.close();

    final migrated = AppDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    final version = await migrated
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data.values.first, 5);
    final tables = await migrated
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'app_settings'",
        )
        .get();
    expect(tables, hasLength(1));
    expect(await migrated.select(migrated.appSettingsEntries).get(), isEmpty);
    expect(
      await AppSettingsRepository(migrated, clock: clock.call).get(),
      AppSettings.defaults,
    );

    final book = await BookRepository(
      migrated,
      clock: clock.call,
    ).getBook('book');
    expect(book?.title, 'The Quiet Slope');
    expect(book?.subtitle, 'A kept subtitle');
    expect(book?.authors.map((author) => author.name), [
      'Ada Lovelace',
      'Grace Hopper',
    ]);
    final newReader = ReaderRepository(migrated, clock: clock.call);
    expect((await newReader.getProgress('book'))?.percent, 0.25);
    final bookmarks = await newReader.watchBookmarks('book').first;
    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.label, 'Start');
    final highlights = await newReader.watchHighlights('book').first;
    expect(highlights, hasLength(1));
    expect(highlights.single.text, 'Hello');
    expect(highlights.single.note, 'Note');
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
    final storedSessions = await ReadingSessionRepository(
      migrated,
      clock: clock.call,
    ).getSessions(bookId: 'book');
    expect(storedSessions, hasLength(1));
    expect(storedSessions.single.durationSeconds, 600);
  });
}
