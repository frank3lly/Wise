import 'package:drift/drift.dart';

import '../../features/library/domain/book_format.dart';
import '../../features/library/domain/reading_status.dart';
import '../../features/reading/domain/highlight.dart';
import '../../features/reading/domain/reader_preferences.dart';
import 'converters.dart';

part 'app_database.g.dart';

/// Books in the local library.
@DataClassName('BookRow')
@TableIndex(name: 'books_status', columns: {#status})
@TableIndex(name: 'books_title', columns: {#title})
@TableIndex(name: 'books_file_identity', columns: {#fileHash, #format})
class Books extends Table {
  TextColumn get id => text()();

  TextColumn get title => text()();

  TextColumn get subtitle => text().nullable()();

  TextColumn get description => text().nullable()();

  TextColumn get format => text().map(const BookFormatConverter())();

  /// Lowercase SHA-256 hexadecimal.
  TextColumn get fileHash => text()();

  /// File size in bytes.
  IntColumn get fileSize => integer()();

  IntColumn get pageCount => integer().nullable()();

  IntColumn get wordCount => integer().nullable()();

  TextColumn get status => text()
      .map(const ReadingStatusConverter())
      .withDefault(const Constant('to_read'))();

  IntColumn get rating => integer().nullable()();

  DateTimeColumn get startedAt => dateTime().nullable()();

  DateTimeColumn get finishedAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  /// The tombstone timestamp. A non-null value hides the book from the shelf.
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// Path relative to the application support directory.
  TextColumn get filePath => text()();

  /// Path relative to the application support directory.
  TextColumn get coverPath => text().nullable()();

  DateTimeColumn get importedAt => dateTime()();

  DateTimeColumn get lastOpenedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Authors referenced by books. Names are shared between books.
@DataClassName('AuthorRow')
class Authors extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get sortName => text().nullable()();

  TextColumn get bio => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The ordered link between a book and its authors.
@DataClassName('BookAuthorRow')
@TableIndex(name: 'book_authors_author_id', columns: {#authorId})
class BookAuthors extends Table {
  TextColumn get bookId => text().references(Books, #id)();

  TextColumn get authorId => text().references(Authors, #id)();

  /// Zero-based position in the author list shown by the interface.
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {bookId, authorId};
}

/// The saved position for one book.
@DataClassName('ReadingProgressRow')
@TableIndex(name: 'reading_progress_book', columns: {#bookId}, unique: true)
class ReadingProgressEntries extends Table {
  @override
  String get tableName => 'reading_progress';

  TextColumn get id => text()();

  TextColumn get bookId => text().references(Books, #id)();

  /// JSON encoded reading locator.
  TextColumn get locator => text()();

  RealColumn get percent => real()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Saved reading positions with optional labels.
@DataClassName('BookmarkRow')
@TableIndex(name: 'bookmarks_book', columns: {#bookId})
@TableIndex(name: 'bookmarks_book_sort', columns: {#bookId, #sortIndex})
class BookmarkEntries extends Table {
  @override
  String get tableName => 'bookmarks';

  TextColumn get id => text()();

  TextColumn get bookId => text().references(Books, #id)();

  /// JSON encoded reading locator.
  TextColumn get locator => text()();

  /// Page number for PDF bookmarks.
  IntColumn get sortIndex => integer()();

  TextColumn get label => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Text highlights with optional notes and text snapshots.
@DataClassName('HighlightRow')
@TableIndex(name: 'highlights_book', columns: {#bookId})
@TableIndex(name: 'highlights_book_sort', columns: {#bookId, #sortIndex})
class HighlightEntries extends Table {
  @override
  String get tableName => 'highlights';

  TextColumn get id => text()();

  TextColumn get bookId => text().references(Books, #id)();

  /// JSON encoded reading locator with normalized rectangles.
  TextColumn get locator => text()();

  /// Page number for PDF highlights.
  IntColumn get sortIndex => integer()();

  TextColumn get color => text().map(const HighlightColorConverter())();

  TextColumn get note => text().nullable()();

  /// Snapshot of the selected text.
  TextColumn get textContent => text().named('text').nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Append-only measured reading segments for books.
@DataClassName('ReadingSessionRow')
@TableIndex(name: 'reading_sessions_book', columns: {#bookId})
@TableIndex(name: 'reading_sessions_started', columns: {#startedAt})
class ReadingSessionEntries extends Table {
  @override
  String get tableName => 'reading_sessions';

  TextColumn get id => text()();

  TextColumn get bookId => text().references(Books, #id)();

  DateTimeColumn get startedAt => dateTime()();

  DateTimeColumn get endedAt => dateTime()();

  IntColumn get durationSeconds => integer()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local client settings. A single optional row with id 1 when present.
@DataClassName('AppSettingsRow')
class AppSettingsEntries extends Table {
  @override
  String get tableName => 'app_settings';

  IntColumn get id => integer()();

  TextColumn get serverUrl => text().nullable()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local EPUB reading preferences. A single row with id 1 when present.
@DataClassName('ReaderPreferencesRow')
class ReaderPreferencesEntries extends Table {
  @override
  String get tableName => 'reader_preferences';

  IntColumn get id => integer()();

  RealColumn get fontSize => real()();

  RealColumn get lineHeight => real()();

  TextColumn get margin => text().map(const ReaderMarginConverter())();

  TextColumn get theme => text().map(const ReaderThemeConverter())();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The local source of truth for the library and reader.
@DriftDatabase(
  tables: [
    Books,
    Authors,
    BookAuthors,
    ReadingProgressEntries,
    BookmarkEntries,
    HighlightEntries,
    ReaderPreferencesEntries,
    ReadingSessionEntries,
    AppSettingsEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
      },
      onUpgrade: (migrator, from, to) async {
        if (from < 2) {
          await migrator.createTable(readingProgressEntries);
          await migrator.createTable(bookmarkEntries);
          await migrator.createTable(highlightEntries);
          await migrator.createIndex(readingProgressBook);
          await migrator.createIndex(bookmarksBook);
          await migrator.createIndex(bookmarksBookSort);
          await migrator.createIndex(highlightsBook);
          await migrator.createIndex(highlightsBookSort);
        }
        if (from < 3) {
          await migrator.createTable(readerPreferencesEntries);
        }
        if (from < 4) {
          await migrator.createTable(readingSessionEntries);
          await migrator.createIndex(readingSessionsBook);
          await migrator.createIndex(readingSessionsStarted);
        }
        if (from < 5) {
          await migrator.createTable(appSettingsEntries);
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }
}
