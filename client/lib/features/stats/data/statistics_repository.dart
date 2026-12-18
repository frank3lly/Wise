import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/statistics.dart';

/// Computes local statistics from stored sessions and books on demand.
class StatisticsRepository {
  StatisticsRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Loads statistics for the selected [range], defaulting to today from the
  /// repository clock when [now] is not supplied.
  Future<StatisticsSnapshot> getStatistics({
    StatisticsRange range = StatisticsRange.thirty,
    DateTime? now,
  }) async {
    final rows = await _joinedQuery().get();
    final loaded = _rowsFromJoined(rows);
    return aggregateStatistics(
      sessions: loaded.sessions,
      books: loaded.books,
      now: now ?? _clock(),
      range: range,
    );
  }

  /// Watches statistics, updating when sessions or book titles change.
  Stream<StatisticsSnapshot> watchStatistics({
    StatisticsRange range = StatisticsRange.thirty,
    DateTime? now,
  }) {
    return _joinedQuery().watch().map((rows) {
      final loaded = _rowsFromJoined(rows);
      return aggregateStatistics(
        sessions: loaded.sessions,
        books: loaded.books,
        now: now ?? _clock(),
        range: range,
      );
    });
  }

  JoinedSelectStatement<HasResultSet, dynamic> _joinedQuery() {
    return _db.select(_db.readingSessionEntries).join([
      innerJoin(
        _db.books,
        _db.books.id.equalsExp(_db.readingSessionEntries.bookId),
      ),
    ])..where(_db.readingSessionEntries.deletedAt.isNull());
  }

  _LoadedRows _rowsFromJoined(List<TypedResult> rows) {
    final sessions = <ReadingSessionRow>[];
    final booksById = <String, BookRow>{};
    for (final row in rows) {
      sessions.add(row.readTable(_db.readingSessionEntries));
      final book = row.readTable(_db.books);
      booksById[book.id] = book;
    }
    return _LoadedRows(sessions: sessions, books: booksById.values.toList());
  }
}

class _LoadedRows {
  const _LoadedRows({required this.sessions, required this.books});

  final List<ReadingSessionRow> sessions;
  final List<BookRow> books;
}

/// Pure aggregation used by the repository and testable without a database.
StatisticsSnapshot aggregateStatistics({
  required List<ReadingSessionRow> sessions,
  required List<BookRow> books,
  required DateTime now,
  required StatisticsRange range,
}) {
  final today = CalendarDay.fromDateTime(now);
  final to = today;
  final from = today.addDays(-(range.days - 1));

  final positiveSessions = [
    for (final session in sessions)
      if (session.deletedAt == null && session.durationSeconds > 0) session,
  ];
  final hasReadingHistory = positiveSessions.isNotEmpty;

  final booksById = <String, BookRow>{for (final book in books) book.id: book};

  final rangeSessions = [
    for (final session in positiveSessions)
      if (_isInRange(CalendarDay.fromDateTime(session.startedAt), from, to))
        session,
  ];

  var totalSeconds = 0;
  var sessionCount = 0;
  final dailyDurations = <CalendarDay, int>{};
  final dailySessionCounts = <CalendarDay, int>{};
  final bookTotals = <String, _MutableBookTotal>{};

  for (final session in rangeSessions) {
    final day = CalendarDay.fromDateTime(session.startedAt);
    final duration = session.durationSeconds;
    totalSeconds += duration;
    sessionCount++;
    dailyDurations[day] = (dailyDurations[day] ?? 0) + duration;
    dailySessionCounts[day] = (dailySessionCounts[day] ?? 0) + 1;

    final bookTotal = bookTotals.putIfAbsent(
      session.bookId,
      _MutableBookTotal.new,
    );
    bookTotal.durationSeconds += duration;
    bookTotal.sessionCount++;
    final endedAt = session.endedAt.toUtc();
    if (bookTotal.lastReadAt == null ||
        endedAt.isAfter(bookTotal.lastReadAt!)) {
      bookTotal.lastReadAt = endedAt;
    }
  }

  final averageSessionSeconds = sessionCount == 0
      ? 0
      : (totalSeconds / sessionCount).round();

  final daily = <DailyStat>[];
  DailyStat? bestDay;
  var day = from;
  while (!day.isAfter(to)) {
    final stat = DailyStat(
      day: day,
      durationSeconds: dailyDurations[day] ?? 0,
      sessionCount: dailySessionCounts[day] ?? 0,
    );
    daily.add(stat);
    if (stat.durationSeconds > 0 &&
        (bestDay == null || stat.durationSeconds > bestDay.durationSeconds)) {
      bestDay = stat;
    }
    day = day.addDays(1);
  }

  final readingDays = <CalendarDay>{
    for (final session in positiveSessions)
      CalendarDay.fromDateTime(session.startedAt),
  };
  final sortedReadingDays = readingDays.toList()..sort();
  var longestStreakDays = 0;
  var run = 0;
  CalendarDay? previousDay;
  for (final readingDay in sortedReadingDays) {
    if (previousDay != null && readingDay == previousDay.addDays(1)) {
      run++;
    } else {
      run = 1;
    }
    if (run > longestStreakDays) longestStreakDays = run;
    previousDay = readingDay;
  }

  var currentStreakDays = 0;
  CalendarDay? streakCursor;
  if (readingDays.contains(today)) {
    streakCursor = today;
  } else if (readingDays.contains(today.addDays(-1))) {
    streakCursor = today.addDays(-1);
  }
  while (streakCursor != null && readingDays.contains(streakCursor)) {
    currentStreakDays++;
    streakCursor = streakCursor.addDays(-1);
  }

  final bookStats = <BookStat>[];
  for (final entry in bookTotals.entries) {
    final book = booksById[entry.key];
    if (book == null) continue;
    final total = entry.value;
    bookStats.add(
      BookStat(
        bookId: entry.key,
        title: book.title,
        durationSeconds: total.durationSeconds,
        sessionCount: total.sessionCount,
        lastReadAt: total.lastReadAt,
      ),
    );
  }
  bookStats.sort((a, b) {
    final durationComparison = b.durationSeconds.compareTo(a.durationSeconds);
    if (durationComparison != 0) return durationComparison;
    final titleComparison = a.title.toLowerCase().compareTo(
      b.title.toLowerCase(),
    );
    if (titleComparison != 0) return titleComparison;
    return a.bookId.compareTo(b.bookId);
  });

  return StatisticsSnapshot(
    range: range,
    from: from,
    to: to,
    totalSeconds: totalSeconds,
    sessionCount: sessionCount,
    averageSessionSeconds: averageSessionSeconds,
    bestDay: bestDay,
    currentStreakDays: currentStreakDays,
    longestStreakDays: longestStreakDays,
    daily: daily,
    books: bookStats,
    hasReadingHistory: hasReadingHistory,
  );
}

bool _isInRange(CalendarDay day, CalendarDay from, CalendarDay to) {
  return !day.isBefore(from) && !day.isAfter(to);
}

class _MutableBookTotal {
  int durationSeconds = 0;
  int sessionCount = 0;
  DateTime? lastReadAt;
}

/// Provides the statistics repository backed by the application database.
final statisticsRepositoryProvider = Provider<StatisticsRepository>((ref) {
  return StatisticsRepository(ref.watch(appDatabaseProvider));
});

/// Watches local statistics for one selected range.
final statisticsProvider =
    StreamProvider.family<StatisticsSnapshot, StatisticsRange>((ref, range) {
      return ref
          .watch(statisticsRepositoryProvider)
          .watchStatistics(range: range);
    });
