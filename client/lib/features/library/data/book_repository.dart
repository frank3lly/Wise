import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/author_summary.dart';
import '../domain/book_details.dart';
import '../domain/book_format.dart';
import '../domain/library_book.dart';
import '../domain/library_sort.dart';
import '../domain/reading_status.dart';
import '../domain/reading_status_filter.dart';

/// Reads and writes the local library records.
class BookRepository {
  BookRepository(this._db, {Uuid? uuid, DateTime Function()? clock})
    : _uuid = uuid ?? const Uuid(),
      _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final Uuid _uuid;
  final DateTime Function() _clock;

  /// Watches the active shelf with search, status filtering and sorting applied.
  Stream<List<LibraryBook>> watchLibrary({
    required String search,
    required LibrarySort sort,
    required ReadingStatusFilter filter,
  }) {
    final query =
        _db.select(_db.books).join([
            leftOuterJoin(
              _db.bookAuthors,
              _db.bookAuthors.bookId.equalsExp(_db.books.id),
            ),
            leftOuterJoin(
              _db.authors,
              _db.authors.id.equalsExp(_db.bookAuthors.authorId),
            ),
          ])
          ..where(_db.books.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(_db.bookAuthors.position),
            OrderingTerm.asc(_db.authors.name),
          ]);

    return query.watch().map((rows) {
      final books = _groupRows(rows);
      final term = search.trim().toLowerCase();

      if (filter.status != null) {
        books.retainWhere((book) => book.status == filter.status);
      }

      if (term.isNotEmpty) {
        books.retainWhere((book) {
          return book.title.toLowerCase().contains(term) ||
              (book.subtitle?.toLowerCase().contains(term) ?? false) ||
              book.authors.any((author) => author.toLowerCase().contains(term));
        });
      }

      switch (sort) {
        case LibrarySort.recent:
          books.sort((a, b) => b.recentAt.compareTo(a.recentAt));
        case LibrarySort.title:
          books.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
        case LibrarySort.author:
          books.sort((a, b) {
            final aName = a.authors.isEmpty ? '' : a.authors.first;
            final bName = b.authors.isEmpty ? '' : b.authors.first;
            return aName.toLowerCase().compareTo(bName.toLowerCase());
          });
      }

      return books;
    });
  }

  /// Watches how many active books carry each reading status.
  Stream<Map<ReadingStatus, int>> watchStatusCounts() {
    final query = _db.select(_db.books)
      ..where((book) => book.deletedAt.isNull());
    return query.watch().map((rows) {
      final counts = <ReadingStatus, int>{
        for (final status in ReadingStatus.values) status: 0,
      };
      final now = _clock();
      for (final row in rows) {
        final status = _effectiveStatus(row, now);
        counts[status] = (counts[status] ?? 0) + 1;
      }
      return counts;
    });
  }

  /// Reads the full record for an active book, or null when it is absent.
  Future<BookDetails?> getBook(String id) async {
    final query =
        _db.select(_db.books).join([
            leftOuterJoin(
              _db.bookAuthors,
              _db.bookAuthors.bookId.equalsExp(_db.books.id),
            ),
            leftOuterJoin(
              _db.authors,
              _db.authors.id.equalsExp(_db.bookAuthors.authorId),
            ),
          ])
          ..where(_db.books.id.equals(id) & _db.books.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(_db.bookAuthors.position),
            OrderingTerm.asc(_db.authors.name),
          ]);

    final rows = await query.get();
    if (rows.isEmpty) return null;

    final book = rows.first.readTable(_db.books);
    final authors = <AuthorSummary>[];
    for (final row in rows) {
      final author = row.readTableOrNull(_db.authors);
      if (author == null) continue;
      authors.add(AuthorSummary(id: author.id, name: author.name));
    }

    return BookDetails(
      id: book.id,
      title: book.title,
      subtitle: book.subtitle,
      description: book.description,
      authors: authors,
      format: book.format,
      status: _effectiveStatus(book, _clock()),
      rating: book.rating,
      pageCount: book.pageCount,
      wordCount: book.wordCount,
      fileHash: book.fileHash,
      fileSize: book.fileSize,
      filePath: book.filePath,
      coverPath: book.coverPath,
      createdAt: book.createdAt,
      updatedAt: book.updatedAt,
      deletedAt: book.deletedAt,
      importedAt: book.importedAt,
      lastOpenedAt: book.lastOpenedAt,
      startedAt: book.startedAt,
      finishedAt: book.finishedAt,
    );
  }

  /// Returns true when any book record with [id] exists, including tombstones.
  Future<bool> hasBookRecord(String id) async {
    final row =
        await (_db.select(_db.books)
              ..where((book) => book.id.equals(id))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  /// Finds an active book by its file identity. Deleted rows are ignored.
  Future<LibraryBook?> findActiveByFileIdentity(
    String fileHash,
    BookFormat format,
  ) async {
    final row =
        await (_db.select(_db.books)
              ..where(
                (book) =>
                    book.fileHash.equals(fileHash.toLowerCase()) &
                    book.format.equalsValue(format) &
                    book.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return null;
    return _libraryBookFor(row);
  }

  /// Inserts an imported book, its authors and the ordered links atomically.
  Future<void> insertImportedBook({
    required String id,
    required String title,
    required BookFormat format,
    required String fileHash,
    required int fileSize,
    required String filePath,
    String? subtitle,
    String? description,
    String? coverPath,
    int? pageCount,
    int? wordCount,
    List<String> authors = const [],
    ReadingStatus status = ReadingStatus.toRead,
  }) async {
    final now = _clock();
    final normalizedHash = fileHash.toLowerCase();

    await _db.transaction(() async {
      await _db
          .into(_db.books)
          .insert(
            BooksCompanion.insert(
              id: id,
              title: title,
              format: format,
              fileHash: normalizedHash,
              fileSize: fileSize,
              filePath: filePath,
              createdAt: now,
              updatedAt: now,
              importedAt: now,
              subtitle: Value(subtitle),
              description: Value(description),
              coverPath: Value(coverPath),
              pageCount: Value(pageCount),
              wordCount: Value(wordCount),
              status: Value(status),
            ),
          );

      var position = 0;
      for (final rawName in authors) {
        final name = rawName.trim();
        if (name.isEmpty) continue;

        final existing =
            await (_db.select(_db.authors)
                  ..where(
                    (author) =>
                        author.name.lower().equals(name.toLowerCase()) &
                        author.deletedAt.isNull(),
                  )
                  ..limit(1))
                .getSingleOrNull();

        final authorId = existing?.id ?? _uuid.v4();
        if (existing == null) {
          await _db
              .into(_db.authors)
              .insert(
                AuthorsCompanion.insert(
                  id: authorId,
                  name: name,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }

        await _db
            .into(_db.bookAuthors)
            .insert(
              BookAuthorsCompanion.insert(
                bookId: id,
                authorId: authorId,
                position: Value(position),
              ),
            );
        position++;
      }
    });
  }

  /// Changes the reading status and keeps the reading timestamps consistent.
  Future<void> updateStatus(String id, ReadingStatus status) async {
    final now = _clock();
    await _db.transaction(() async {
      final current =
          await (_db.select(_db.books)
                ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
              .getSingleOrNull();
      if (current == null) return;

      var startedAt = current.startedAt;
      if (status == ReadingStatus.reading && startedAt == null) {
        startedAt = now;
      }

      DateTime? finishedAt = current.finishedAt;
      if (status == ReadingStatus.finished) {
        finishedAt ??= now;
      } else {
        finishedAt = null;
      }

      await (_db.update(
        _db.books,
      )..where((book) => book.id.equals(id) & book.deletedAt.isNull())).write(
        BooksCompanion(
          status: Value(status),
          startedAt: Value(startedAt),
          finishedAt: Value(finishedAt),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Marks a book as finished once, preserving its reading timestamps.
  ///
  /// Calling this on an already finished or missing book is a no-op.
  Future<void> markFinished(String id) async {
    final now = _clock();
    await _db.transaction(() async {
      final current =
          await (_db.select(_db.books)
                ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
              .getSingleOrNull();
      if (current == null || current.status == ReadingStatus.finished) return;

      await (_db.update(
        _db.books,
      )..where((book) => book.id.equals(id) & book.deletedAt.isNull())).write(
        BooksCompanion(
          status: const Value(ReadingStatus.finished),
          startedAt: Value(current.startedAt ?? now),
          finishedAt: Value(current.finishedAt ?? now),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Updates the local relative file path for an active book.
  Future<void> updateFilePath(String id, String filePath) async {
    final now = _clock();
    await (_db.update(
      _db.books,
    )..where((book) => book.id.equals(id) & book.deletedAt.isNull())).write(
      BooksCompanion(filePath: Value(filePath), updatedAt: Value(now)),
    );
  }

  /// Stores a total page count once when the book does not have one yet.
  ///
  /// Returns true when the row was updated.
  Future<bool> updatePageCountIfMissing(String id, int pageCount) async {
    if (pageCount < 1) {
      throw ArgumentError.value(pageCount, 'pageCount', 'Must be at least 1');
    }
    final now = _clock();
    return _db.transaction(() async {
      final current =
          await (_db.select(_db.books)
                ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
              .getSingleOrNull();
      if (current == null || current.pageCount != null) return false;
      await (_db.update(
        _db.books,
      )..where((book) => book.id.equals(id) & book.deletedAt.isNull())).write(
        BooksCompanion(pageCount: Value(pageCount), updatedAt: Value(now)),
      );
      return true;
    });
  }

  /// Stores a rating from 0 to 5, or null for unrated.
  Future<void> updateRating(String id, int? rating) async {
    if (rating != null && (rating < 0 || rating > 5)) {
      throw ArgumentError.value(rating, 'rating', 'Rating must be 0 to 5');
    }

    final now = _clock();
    await (_db.update(_db.books)
          ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
        .write(BooksCompanion(rating: Value(rating), updatedAt: Value(now)));
  }

  /// Records that the reader opened the book.
  ///
  /// A `to_read`, `paused` or `abandoned` book moves to `reading` with a start
  /// date. `finished` books only update `lastOpenedAt` without churning
  /// `updatedAt`.
  Future<void> markOpened(String id) async {
    final now = _clock();
    await _db.transaction(() async {
      final current =
          await (_db.select(_db.books)
                ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
              .getSingleOrNull();
      if (current == null) return;

      final movesToReading =
          current.status == ReadingStatus.toRead ||
          current.status == ReadingStatus.paused ||
          current.status == ReadingStatus.abandoned;
      if (movesToReading) {
        await (_db.update(
          _db.books,
        )..where((book) => book.id.equals(id) & book.deletedAt.isNull())).write(
          BooksCompanion(
            lastOpenedAt: Value(now),
            status: Value(ReadingStatus.reading),
            startedAt: Value(current.startedAt ?? now),
            updatedAt: Value(now),
          ),
        );
      } else {
        await (_db.update(_db.books)
              ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
            .write(BooksCompanion(lastOpenedAt: Value(now)));
      }
    });
  }

  /// Watches the sum of stored book file sizes for active books.
  Stream<int> watchActiveFileBytes() {
    final query = _db.select(_db.books)
      ..where((book) => book.deletedAt.isNull());
    return query.watch().map(
      (rows) => rows.fold<int>(0, (total, row) => total + row.fileSize),
    );
  }

  /// Watches the active book with the latest `lastOpenedAt`, or null.
  Stream<LibraryBook?> watchLastOpenedBook() {
    final query =
        _db.select(_db.books).join([
            leftOuterJoin(
              _db.bookAuthors,
              _db.bookAuthors.bookId.equalsExp(_db.books.id),
            ),
            leftOuterJoin(
              _db.authors,
              _db.authors.id.equalsExp(_db.bookAuthors.authorId),
            ),
          ])
          ..where(
            _db.books.deletedAt.isNull() & _db.books.lastOpenedAt.isNotNull(),
          )
          ..orderBy([
            OrderingTerm.desc(_db.books.lastOpenedAt),
            OrderingTerm.asc(_db.books.id),
            OrderingTerm.asc(_db.bookAuthors.position),
            OrderingTerm.asc(_db.authors.name),
          ]);

    return query.watch().map((rows) {
      final books = _groupRows(rows);
      return books.isEmpty ? null : books.first;
    });
  }

  /// Hides the book from the shelf and keeps its row as a tombstone.
  ///
  /// Reader progress, bookmarks and highlights belonging to the book are
  /// tombstoned in the same transaction.
  Future<void> softDelete(String id) async {
    final now = _clock();
    await _db.transaction(() async {
      await (_db.update(_db.books)
            ..where((book) => book.id.equals(id) & book.deletedAt.isNull()))
          .write(BooksCompanion(deletedAt: Value(now), updatedAt: Value(now)));

      await (_db.update(_db.readingProgressEntries)..where(
            (progress) =>
                progress.bookId.equals(id) & progress.deletedAt.isNull(),
          ))
          .write(
            ReadingProgressEntriesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      await (_db.update(_db.bookmarkEntries)..where(
            (bookmark) =>
                bookmark.bookId.equals(id) & bookmark.deletedAt.isNull(),
          ))
          .write(
            BookmarkEntriesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      await (_db.update(_db.highlightEntries)..where(
            (highlight) =>
                highlight.bookId.equals(id) & highlight.deletedAt.isNull(),
          ))
          .write(
            HighlightEntriesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    });
  }

  /// Persists inactivity transitions for reading and paused books.
  Future<void> syncAutomaticStatuses() async {
    final now = _clock();
    final rows = await (_db.select(
      _db.books,
    )..where((book) => book.deletedAt.isNull())).get();
    final updates = <String, ReadingStatus>{};
    for (final row in rows) {
      final next = _effectiveStatus(row, now);
      if (next != row.status) updates[row.id] = next;
    }
    if (updates.isEmpty) return;

    await _db.transaction(() async {
      for (final entry in updates.entries) {
        await (_db.update(_db.books)..where(
              (book) => book.id.equals(entry.key) & book.deletedAt.isNull(),
            ))
            .write(
              BooksCompanion(status: Value(entry.value), updatedAt: Value(now)),
            );
      }
    });
  }

  ReadingStatus _effectiveStatus(BookRow book, DateTime now) {
    return ReadingStatusAutomation.resolve(
      current: book.status,
      now: now,
      lastOpenedAt: book.lastOpenedAt,
      startedAt: book.startedAt,
      updatedAt: book.updatedAt,
    );
  }

  Future<LibraryBook?> _libraryBookFor(BookRow book) async {
    final authorRows =
        await (_db.select(_db.bookAuthors).join([
                innerJoin(
                  _db.authors,
                  _db.authors.id.equalsExp(_db.bookAuthors.authorId),
                ),
              ])
              ..where(_db.bookAuthors.bookId.equals(book.id))
              ..orderBy([OrderingTerm.asc(_db.bookAuthors.position)]))
            .get();

    final authors = [
      for (final row in authorRows)
        if (row.readTableOrNull(_db.authors) case final author?) author.name,
    ];

    return LibraryBook(
      id: book.id,
      title: book.title,
      subtitle: book.subtitle,
      authors: authors,
      format: book.format,
      status: _effectiveStatus(book, _clock()),
      rating: book.rating,
      pageCount: book.pageCount,
      coverPath: book.coverPath,
      importedAt: book.importedAt,
      lastOpenedAt: book.lastOpenedAt,
    );
  }

  List<LibraryBook> _groupRows(List<TypedResult> rows) {
    final order = <String>[];
    final books = <String, BookRow>{};
    final authors = <String, List<String>>{};
    final now = _clock();

    for (final row in rows) {
      final book = row.readTable(_db.books);
      if (!books.containsKey(book.id)) {
        books[book.id] = book;
        order.add(book.id);
      }
      final author = row.readTableOrNull(_db.authors);
      if (author != null) {
        authors.putIfAbsent(book.id, () => <String>[]).add(author.name);
      }
    }

    return [
      for (final id in order)
        if (books[id] case final book?)
          LibraryBook(
            id: book.id,
            title: book.title,
            subtitle: book.subtitle,
            authors: authors[id] ?? const [],
            format: book.format,
            status: _effectiveStatus(book, now),
            rating: book.rating,
            pageCount: book.pageCount,
            coverPath: book.coverPath,
            importedAt: book.importedAt,
            lastOpenedAt: book.lastOpenedAt,
          ),
    ];
  }
}

/// Provides the repository backed by the application database.
final bookRepositoryProvider = Provider<BookRepository>((ref) {
  return BookRepository(ref.watch(appDatabaseProvider));
});
