import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/reading_session.dart';

class _SegmentPart {
  const _SegmentPart({
    required this.startedAt,
    required this.endedAt,
    required this.durationSeconds,
  });

  final DateTime startedAt;
  final DateTime endedAt;
  final int durationSeconds;
}

/// Records append-only reading segments and reads stored sessions.
class ReadingSessionRepository {
  ReadingSessionRepository(this._db, {Uuid? uuid, DateTime Function()? clock})
    : _uuid = uuid ?? const Uuid(),
      _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final Uuid _uuid;
  final DateTime Function() _clock;

  /// Splits [startedAt] through [endedAt] at local calendar midnights and
  /// stores one immutable row per non-empty whole-second part.
  Future<List<ReadingSession>> recordSegment({
    required String bookId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    final start = startedAt.toUtc();
    final end = endedAt.toUtc();
    if (end.isBefore(start)) {
      throw ArgumentError.value(
        endedAt,
        'endedAt',
        'The segment cannot end before it starts.',
      );
    }
    if (!end.isAfter(start)) return const [];

    final parts = <_SegmentPart>[];
    var cursor = start;
    while (cursor.isBefore(end)) {
      final local = cursor.toLocal();
      final nextMidnight = DateTime(
        local.year,
        local.month,
        local.day + 1,
      ).toUtc();
      final partEnd = end.isBefore(nextMidnight) ? end : nextMidnight;
      final durationSeconds = partEnd.difference(cursor).inSeconds;
      if (durationSeconds > 0) {
        parts.add(
          _SegmentPart(
            startedAt: cursor,
            endedAt: partEnd,
            durationSeconds: durationSeconds,
          ),
        );
      }
      cursor = partEnd;
    }
    if (parts.isEmpty) return const [];

    final now = _clock().toUtc();
    return _db.transaction(() async {
      final inserted = <ReadingSession>[];
      for (final part in parts) {
        final id = _uuid.v4();
        await _db
            .into(_db.readingSessionEntries)
            .insert(
              ReadingSessionEntriesCompanion.insert(
                id: id,
                bookId: bookId,
                startedAt: part.startedAt,
                endedAt: part.endedAt,
                durationSeconds: part.durationSeconds,
                createdAt: now,
                updatedAt: now,
              ),
            );
        inserted.add(
          ReadingSession(
            id: id,
            bookId: bookId,
            startedAt: part.startedAt,
            endedAt: part.endedAt,
            durationSeconds: part.durationSeconds,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      return inserted;
    });
  }

  /// Returns active session rows ordered by start time, then creation and id.
  Future<List<ReadingSession>> getSessions({String? bookId}) async {
    final rows = await _activeQuery(bookId).get();
    return [for (final row in rows) _sessionFromRow(row)];
  }

  /// Watches active session rows in the same order as [getSessions].
  Stream<List<ReadingSession>> watchSessions({String? bookId}) {
    return _activeQuery(bookId)
        .watch()
        .map((rows) => [for (final row in rows) _sessionFromRow(row)]);
  }

  SimpleSelectStatement<$ReadingSessionEntriesTable, ReadingSessionRow>
  _activeQuery(String? bookId) {
    return _db.select(_db.readingSessionEntries)
      ..where((session) {
        final active = session.deletedAt.isNull();
        return bookId == null ? active : active & session.bookId.equals(bookId);
      })
      ..orderBy([
        (session) => OrderingTerm.asc(session.startedAt),
        (session) => OrderingTerm.asc(session.createdAt),
        (session) => OrderingTerm.asc(session.id),
      ]);
  }

  ReadingSession _sessionFromRow(ReadingSessionRow row) {
    return ReadingSession(
      id: row.id,
      bookId: row.bookId,
      startedAt: row.startedAt,
      endedAt: row.endedAt,
      durationSeconds: row.durationSeconds,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      deviceId: row.deviceId,
    );
  }
}

/// Provides the reading session repository backed by the application database.
final readingSessionRepositoryProvider = Provider<ReadingSessionRepository>((
  ref,
) {
  return ReadingSessionRepository(ref.watch(appDatabaseProvider));
});
