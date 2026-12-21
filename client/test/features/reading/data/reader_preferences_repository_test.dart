import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_preferences_repository.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late ReaderPreferencesRepository repository;

  setUp(() {
    database = openTestDatabase();
    clock = TestClock();
    repository = ReaderPreferencesRepository(database, clock: clock.call);
  });

  tearDown(() async {
    await database.close();
  });

  test('returns the defaults when no row is stored', () async {
    expect(await repository.getOrDefault(), ReaderPreferences.defaults);
    expect(ReaderPreferences.defaults.fontSize, 19);
    expect(ReaderPreferences.defaults.lineHeight, 1.85);
    expect(ReaderPreferences.defaults.margin, ReaderMargin.standard);
    expect(ReaderPreferences.defaults.theme, ReaderTheme.night);
    expect(await repository.watch().first, ReaderPreferences.defaults);
  });

  test('saves, updates updatedAt and reloads preferences', () async {
    final saved = ReaderPreferences(
      fontSize: 22,
      lineHeight: 1.6,
      margin: ReaderMargin.wide,
      theme: ReaderTheme.sepia,
    );
    await repository.save(saved);
    expect(await repository.getOrDefault(), saved);
    expect(await repository.watch().first, saved);

    final row = await database
        .select(database.readerPreferencesEntries)
        .getSingle();
    expect(row.id, 1);
    expect(row.fontSize, 22);
    expect(row.lineHeight, 1.6);
    expect(row.margin, ReaderMargin.wide);
    expect(row.theme, ReaderTheme.sepia);
    expect(row.updatedAt, clock.current);

    clock.advance();
    final updated = saved.copyWith(fontSize: 20, theme: ReaderTheme.light);
    await repository.save(updated);
    final rows = await database.select(database.readerPreferencesEntries).get();
    expect(rows, hasLength(1));
    expect(rows.single.updatedAt, clock.current);
    expect(await repository.getOrDefault(), updated);
  });

  test('validates font size, line height and wire enum values', () {
    for (final fontSize in [13.9, 28.1, double.nan, double.infinity]) {
      expect(() => ReaderPreferences(fontSize: fontSize), throwsArgumentError);
    }
    for (final lineHeight in [1.29, 2.21, double.nan]) {
      expect(
        () => ReaderPreferences(lineHeight: lineHeight),
        throwsArgumentError,
      );
    }
    expect(() => ReaderMargin.fromWire('huge'), throwsArgumentError);
    expect(() => ReaderTheme.fromWire('blue'), throwsArgumentError);
  });

  test('invalid stored enum strings are rejected', () async {
    await database.customStatement(
      "INSERT INTO reader_preferences "
      "(id, font_size, line_height, margin, theme, updated_at) VALUES "
      "(1, 19, 1.85, 'bad-margin', 'night', '2026-01-01T00:00:00.000Z')",
    );
    await expectLater(repository.getOrDefault(), throwsArgumentError);
  });

  test(
    'migration from version 2 to the current schema preserves rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'wise_preferences_migration_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File(p.join(directory.path, 'wise.sqlite'));

      final before = AppDatabase(NativeDatabase(file));
      final bookRepository = BookRepository(before, clock: clock.call);
      final readerRepository = ReaderRepository(before, clock: clock.call);
      await bookRepository.insertImportedBook(
        id: 'book',
        title: 'The Quiet Slope',
        authors: const ['Ada Lovelace'],
        format: BookFormat.epub,
        fileHash: 'a' * 64,
        fileSize: 10,
        filePath: 'books/book.epub',
      );
      await readerRepository.saveProgress(
        bookId: 'book',
        locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
        percent: 0.2,
      );
      await readerRepository.addBookmark(
        bookId: 'book',
        locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/6)', chapterIndex: 0),
      );
      await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: EpubLocator(
              cfi: 'epubcfi(/6/2!/4/4)',
              cfiRange: 'epubcfi(/6/2!/4/4,/1:0,/1:5)',
              chapterIndex: 0,
            ),
            color: HighlightColor.green,
            text: 'Hello',
          ),
        ],
      );
      await before.customStatement('DROP TABLE reader_preferences');
      await before.customStatement('DROP TABLE reading_sessions');
      await before.customStatement('DROP TABLE app_settings');
      await before.customStatement('PRAGMA user_version = 2');
      await before.close();

      final migrated = AppDatabase(NativeDatabase(file));
      addTearDown(migrated.close);
      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 5);
      final tables = await migrated
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('reader_preferences', 'reading_sessions', 'app_settings')",
          )
          .get();
      expect(tables, hasLength(3));
      final prefsRepo = ReaderPreferencesRepository(
        migrated,
        clock: clock.call,
      );
      expect(await prefsRepo.getOrDefault(), ReaderPreferences.defaults);
      final book = await BookRepository(
        migrated,
        clock: clock.call,
      ).getBook('book');
      expect(book?.title, 'The Quiet Slope');
      expect(book?.authors.single.name, 'Ada Lovelace');
      final newReader = ReaderRepository(migrated, clock: clock.call);
      expect((await newReader.getProgress('book'))?.percent, 0.2);
      expect(await newReader.watchBookmarks('book').first, hasLength(1));
      expect(await newReader.watchHighlights('book').first, hasLength(1));
    },
  );
}
