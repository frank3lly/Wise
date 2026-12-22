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

  final previousTo = from.addDays(-1);
  final previousFrom = previousTo.addDays(-(range.days - 1));
  var previousPeriodSeconds = 0;
  for (final session in positiveSessions) {
    final sessionDay = CalendarDay.fromDateTime(session.startedAt);
    if (_isInRange(sessionDay, previousFrom, previousTo)) {
      previousPeriodSeconds += session.durationSeconds;
    }
  }

  final streakDays = <StreakDay>[
    for (var offset = -13; offset <= 0; offset++)
      _streakDay(today.addDays(offset), readingDays, today),
  ];

  final allDailyDurations = <CalendarDay, int>{};
  for (final session in positiveSessions) {
    final sessionDay = CalendarDay.fromDateTime(session.startedAt);
    allDailyDurations[sessionDay] =
        (allDailyDurations[sessionDay] ?? 0) + session.durationSeconds;
  }

  var maxHeatmapDuration = 0;
  final heatmapStart = today.addDays(-111);
  for (var index = 0; index < 112; index++) {
    final duration = allDailyDurations[heatmapStart.addDays(index)] ?? 0;
    if (duration > maxHeatmapDuration) maxHeatmapDuration = duration;
  }
  final heatmap = <HeatmapCell>[
    for (var index = 0; index < 112; index++)
      _heatmapCell(
        heatmapStart.addDays(index),
        allDailyDurations[heatmapStart.addDays(index)] ?? 0,
        maxHeatmapDuration,
      ),
  ];

  final recent = <RecentReadingSession>[];
  final sortedForRecent = [...positiveSessions]
    ..sort((a, b) {
      final started = b.startedAt.compareTo(a.startedAt);
      if (started != 0) return started;
      final ended = b.endedAt.compareTo(a.endedAt);
      if (ended != 0) return ended;
      return a.id.compareTo(b.id);
    });
  for (final session in sortedForRecent) {
    final book = booksById[session.bookId];
    if (book == null) continue;
    recent.add(
      RecentReadingSession(
        id: session.id,
        bookId: session.bookId,
        title: book.title,
        coverPath: book.coverPath,
        startedAt: session.startedAt.toUtc(),
        endedAt: session.endedAt.toUtc(),
        durationSeconds: session.durationSeconds,
      ),
    );
    if (recent.length >= 10) break;
  }

  final timeOfDayDurations = <int, int>{for (var i = 0; i < 4; i++) i: 0};
  final timeOfDayCounts = <int, int>{for (var i = 0; i < 4; i++) i: 0};
  for (final session in rangeSessions) {
    final localHour = session.startedAt.toLocal().hour;
    final bucket = _timeOfDayBucket(localHour);
    timeOfDayDurations[bucket] =
        (timeOfDayDurations[bucket] ?? 0) + session.durationSeconds;
    timeOfDayCounts[bucket] = (timeOfDayCounts[bucket] ?? 0) + 1;
  }
  final timeOfDay = <TimeOfDayStat>[
    for (final bucket in _timeOfDayBuckets)
      TimeOfDayStat(
        label: bucket.label,
        rangeLabel: bucket.rangeLabel,
        startHour: bucket.startHour,
        endHour: bucket.endHour,
        durationSeconds: timeOfDayDurations[bucket.index] ?? 0,
        sessionCount: timeOfDayCounts[bucket.index] ?? 0,
        share: totalSeconds == 0
            ? 0.0
            : (timeOfDayDurations[bucket.index] ?? 0) / totalSeconds,
      ),
  ];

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
    previousPeriodSeconds: previousPeriodSeconds,
    streakDays: streakDays,
    heatmap: heatmap,
    recentSessions: recent,
    timeOfDay: timeOfDay,
  );
}

StreakDay _streakDay(
  CalendarDay day,
  Set<CalendarDay> readingDays,
  CalendarDay today,
) {
  return StreakDay(
    day: day,
    hasReading: readingDays.contains(day),
    isToday: day == today,
  );
}

HeatmapCell _heatmapCell(
  CalendarDay day,
  int durationSeconds,
  int maxDurationSeconds,
) {
  return HeatmapCell(
    day: day,
    durationSeconds: durationSeconds,
    level: computeHeatmapLevel(durationSeconds, maxDurationSeconds),
  );
}

class _TimeOfDayBucket {
  const _TimeOfDayBucket(
    this.index,
    this.label,
    this.rangeLabel,
    this.startHour,
    this.endHour,
  );

  final int index;
  final String label;
  final String rangeLabel;
  final int startHour;
  final int endHour;
}

const _timeOfDayBuckets = [
  _TimeOfDayBucket(0, 'Morning', '06–12', 6, 12),
  _TimeOfDayBucket(1, 'Afternoon', '12–18', 12, 18),
  _TimeOfDayBucket(2, 'Evening', '18–23', 18, 23),
  _TimeOfDayBucket(3, 'Night', '23–06', 23, 6),
];

int _timeOfDayBucket(int hour) {
  if (hour >= 6 && hour < 12) return 0;
  if (hour >= 12 && hour < 18) return 1;
  if (hour >= 18 && hour < 23) return 2;
  return 3;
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
