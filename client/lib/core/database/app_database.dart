import 'package:drift/drift.dart';

import '../../features/library/domain/book_format.dart';
import '../../features/library/domain/reading_status.dart';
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

/// The local source of truth for the library.
@DriftDatabase(tables: [Books, Authors, BookAuthors])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }
}
