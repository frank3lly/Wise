import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/bookmark.dart';
import '../domain/highlight.dart';
import '../domain/reading_locator.dart';
import '../domain/reading_progress.dart';

/// Reads and writes reading progress, bookmarks and highlights.
class ReaderRepository {
  ReaderRepository(this._db, {Uuid? uuid, DateTime Function()? clock})
    : _uuid = uuid ?? const Uuid(),
      _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final Uuid _uuid;
  final DateTime Function() _clock;

  Future<ReadingProgress?> getProgress(String bookId) async {
    final row =
        await (_db.select(_db.readingProgressEntries)
              ..where(
                (progress) =>
                    progress.bookId.equals(bookId) &
                    progress.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return null;
    return _progressFromRow(row);
  }

  Stream<ReadingProgress?> watchProgress(String bookId) {
    return (_db.select(_db.readingProgressEntries)
          ..where(
            (progress) =>
                progress.bookId.equals(bookId) & progress.deletedAt.isNull(),
          )
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? null : _progressFromRow(row));
  }

  Future<void> saveProgress({
    required String bookId,
    required ReadingLocator locator,
    required double percent,
  }) async {
    final clampedPercent = percent.isFinite
        ? percent.clamp(0.0, 1.0)
        : throw ArgumentError.value(percent, 'percent', 'Must be finite');
    final encoded = locator.encode();
    final now = _clock();

    await _db.transaction(() async {
      final existing =
          await (_db.select(_db.readingProgressEntries)
                ..where((progress) => progress.bookId.equals(bookId))
                ..limit(1))
              .getSingleOrNull();

      if (existing != null) {
        await (_db.update(
          _db.readingProgressEntries,
        )..where((progress) => progress.id.equals(existing.id))).write(
          ReadingProgressEntriesCompanion(
            locator: Value(encoded),
            percent: Value(clampedPercent),
            updatedAt: Value(now),
            deletedAt: const Value(null),
          ),
        );
        return;
      }

      await _db
          .into(_db.readingProgressEntries)
          .insert(
            ReadingProgressEntriesCompanion.insert(
              id: _uuid.v4(),
              bookId: bookId,
              locator: encoded,
              percent: clampedPercent,
              createdAt: now,
              updatedAt: now,
            ),
          );
    });
  }

  Stream<List<Bookmark>> watchBookmarks(String bookId) {
    return (_db.select(_db.bookmarkEntries)
          ..where(
            (bookmark) =>
                bookmark.bookId.equals(bookId) & bookmark.deletedAt.isNull(),
          )
          ..orderBy([
            (bookmark) => OrderingTerm.asc(bookmark.sortIndex),
            (bookmark) => OrderingTerm.asc(bookmark.createdAt),
          ]))
        .watch()
        .map((rows) => [for (final row in rows) _bookmarkFromRow(row)]);
  }

  Future<Bookmark> addBookmark({
    required String bookId,
    required ReadingLocator locator,
    String? label,
  }) async {
    final now = _clock();
    final id = _uuid.v4();
    final normalizedLabel = _normalizeLabel(label);
    await _db
        .into(_db.bookmarkEntries)
        .insert(
          BookmarkEntriesCompanion.insert(
            id: id,
            bookId: bookId,
            locator: locator.encode(),
            sortIndex: locator.sortIndex,
            label: Value(normalizedLabel),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return Bookmark(
      id: id,
      bookId: bookId,
      locator: locator,
      sortIndex: locator.sortIndex,
      label: normalizedLabel,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateBookmarkLabel(String id, String? label) async {
    final now = _clock();
    await (_db.update(_db.bookmarkEntries)..where(
          (bookmark) => bookmark.id.equals(id) & bookmark.deletedAt.isNull(),
        ))
        .write(
          BookmarkEntriesCompanion(
            label: Value(_normalizeLabel(label)),
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> deleteBookmark(String id) async {
    final now = _clock();
    await (_db.update(_db.bookmarkEntries)..where(
          (bookmark) => bookmark.id.equals(id) & bookmark.deletedAt.isNull(),
        ))
        .write(
          BookmarkEntriesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
  }

  Stream<List<Highlight>> watchHighlights(String bookId) {
    return (_db.select(_db.highlightEntries)
          ..where(
            (highlight) =>
                highlight.bookId.equals(bookId) & highlight.deletedAt.isNull(),
          )
          ..orderBy([
            (highlight) => OrderingTerm.asc(highlight.sortIndex),
            (highlight) => OrderingTerm.asc(highlight.createdAt),
          ]))
        .watch()
        .map((rows) => [for (final row in rows) _highlightFromRow(row)]);
  }

  Future<List<Highlight>> addHighlights({
    required String bookId,
    required List<HighlightDraft> drafts,
  }) async {
    final activeDrafts = drafts.where((draft) => !draft.isEmpty).toList();
    if (activeDrafts.isEmpty) return const [];

    final now = _clock();
    return _db.transaction(() async {
      final inserted = <Highlight>[];
      for (final draft in activeDrafts) {
        final id = _uuid.v4();
        final note = _normalizeNote(draft.note);
        final text = _normalizeOptionalText(draft.text);
        await _db
            .into(_db.highlightEntries)
            .insert(
              HighlightEntriesCompanion.insert(
                id: id,
                bookId: bookId,
                locator: draft.locator.encode(),
                sortIndex: draft.locator.sortIndex,
                color: draft.color,
                note: Value(note),
                textContent: Value(text),
                createdAt: now,
                updatedAt: now,
              ),
            );
        inserted.add(
          Highlight(
            id: id,
            bookId: bookId,
            locator: draft.locator,
            sortIndex: draft.locator.sortIndex,
            color: draft.color,
            note: note,
            text: text,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      return inserted;
    });
  }

  Future<void> updateHighlight({
    required String id,
    required HighlightColor color,
    String? note,
  }) async {
    final now = _clock();
    await (_db.update(_db.highlightEntries)..where(
          (highlight) => highlight.id.equals(id) & highlight.deletedAt.isNull(),
        ))
        .write(
          HighlightEntriesCompanion(
            color: Value(color),
            note: Value(_normalizeNote(note)),
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> deleteHighlight(String id) async {
    final now = _clock();
    await (_db.update(_db.highlightEntries)..where(
          (highlight) => highlight.id.equals(id) & highlight.deletedAt.isNull(),
        ))
        .write(
          HighlightEntriesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
  }

  ReadingProgress _progressFromRow(ReadingProgressRow row) {
    return ReadingProgress(
      id: row.id,
      bookId: row.bookId,
      locator: ReadingLocator.decode(row.locator),
      percent: row.percent,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      deviceId: row.deviceId,
    );
  }

  Bookmark _bookmarkFromRow(BookmarkRow row) {
    return Bookmark(
      id: row.id,
      bookId: row.bookId,
      locator: ReadingLocator.decode(row.locator),
      sortIndex: row.sortIndex,
      label: row.label,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      deviceId: row.deviceId,
    );
  }

  Highlight _highlightFromRow(HighlightRow row) {
    return Highlight(
      id: row.id,
      bookId: row.bookId,
      locator: ReadingLocator.decode(row.locator),
      sortIndex: row.sortIndex,
      color: row.color,
      note: row.note,
      text: row.textContent,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      deviceId: row.deviceId,
    );
  }

  String? _normalizeLabel(String? label) {
    final trimmed = label?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String? _normalizeOptionalText(String? text) {
    if (text == null || text.isEmpty) return null;
    return text;
  }
}

/// Provides the reader repository backed by the application database.
final readerRepositoryProvider = Provider<ReaderRepository>((ref) {
  return ReaderRepository(ref.watch(appDatabaseProvider));
});

/// Watches the active reading progress for one book.
final readerProgressProvider = StreamProvider.family<ReadingProgress?, String>((
  ref,
  bookId,
) {
  return ref.watch(readerRepositoryProvider).watchProgress(bookId);
});

/// Watches the active bookmarks for one book.
final readerBookmarksProvider = StreamProvider.family<List<Bookmark>, String>((
  ref,
  bookId,
) {
  return ref.watch(readerRepositoryProvider).watchBookmarks(bookId);
});

/// Watches the active highlights for one book.
final readerHighlightsProvider = StreamProvider.family<List<Highlight>, String>(
  (ref, bookId) {
    return ref.watch(readerRepositoryProvider).watchHighlights(bookId);
  },
);
