/// A validated local calendar date without a time of day.
class CalendarDay implements Comparable<CalendarDay> {
  factory CalendarDay(int year, int month, int day) {
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      throw ArgumentError.value(
        '$year-$month-$day',
        'date',
        'Not a real calendar date.',
      );
    }
    return CalendarDay._(year, month, day);
  }

  /// Takes the local calendar date of [dateTime].
  factory CalendarDay.fromDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    return CalendarDay(local.year, local.month, local.day);
  }

  const CalendarDay._(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  /// Local midnight for this calendar date.
  DateTime toLocalDateTime() => DateTime(year, month, day);

  /// Adds calendar days using local date construction, not fixed durations.
  CalendarDay addDays(int days) {
    final date = DateTime(year, month, day + days);
    return CalendarDay(date.year, date.month, date.day);
  }

  bool isBefore(CalendarDay other) => compareTo(other) < 0;

  bool isAfter(CalendarDay other) => compareTo(other) > 0;

  @override
  int compareTo(CalendarDay other) {
    final yearComparison = year.compareTo(other.year);
    if (yearComparison != 0) return yearComparison;
    final monthComparison = month.compareTo(other.month);
    if (monthComparison != 0) return monthComparison;
    return day.compareTo(other.day);
  }

  bool operator <(CalendarDay other) => compareTo(other) < 0;

  bool operator <=(CalendarDay other) => compareTo(other) <= 0;

  bool operator >(CalendarDay other) => compareTo(other) > 0;

  bool operator >=(CalendarDay other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) {
    return other is CalendarDay &&
        other.year == year &&
        other.month == month &&
        other.day == day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

/// Report ranges offered by the Statistics screen.
enum StatisticsRange {
  seven(7, '7d', 'Last 7 days'),
  thirty(30, '30d', 'Last 30 days'),
  ninety(90, '90d', 'Last 90 days');

  const StatisticsRange(this.days, this.shortLabel, this.longLabel);

  static const StatisticsRange defaultRange = StatisticsRange.thirty;

  final int days;
  final String shortLabel;
  final String longLabel;
}

/// One calendar day and the reading recorded on it.
class DailyStat {
  const DailyStat({
    required this.day,
    required this.durationSeconds,
    required this.sessionCount,
  });

  final CalendarDay day;
  final int durationSeconds;
  final int sessionCount;

  @override
  bool operator ==(Object other) {
    return other is DailyStat &&
        other.day == day &&
        other.durationSeconds == durationSeconds &&
        other.sessionCount == sessionCount;
  }

  @override
  int get hashCode => Object.hash(day, durationSeconds, sessionCount);

  @override
  String toString() =>
      'DailyStat(day: $day, durationSeconds: $durationSeconds, '
      'sessionCount: $sessionCount)';
}

/// Reading totals for one book in the selected range.
class BookStat {
  const BookStat({
    required this.bookId,
    required this.title,
    required this.durationSeconds,
    required this.sessionCount,
    this.lastReadAt,
  });

  final String bookId;
  final String title;
  final int durationSeconds;
  final int sessionCount;

  /// Latest session end in the range, in UTC, when available.
  final DateTime? lastReadAt;

  @override
  bool operator ==(Object other) {
    return other is BookStat &&
        other.bookId == bookId &&
        other.title == title &&
        other.durationSeconds == durationSeconds &&
        other.sessionCount == sessionCount &&
        other.lastReadAt == lastReadAt;
  }

  @override
  int get hashCode =>
      Object.hash(bookId, title, durationSeconds, sessionCount, lastReadAt);

  @override
  String toString() =>
      'BookStat(bookId: $bookId, title: $title, '
      'durationSeconds: $durationSeconds, sessionCount: $sessionCount)';
}

/// One day in the 14-day streak square strip.
class StreakDay {
  const StreakDay({
    required this.day,
    required this.hasReading,
    required this.isToday,
  });

  final CalendarDay day;
  final bool hasReading;
  final bool isToday;

  @override
  bool operator ==(Object other) {
    return other is StreakDay &&
        other.day == day &&
        other.hasReading == hasReading &&
        other.isToday == isToday;
  }

  @override
  int get hashCode => Object.hash(day, hasReading, isToday);
}

/// One cell in the 16-week reading-days heatmap.
class HeatmapCell {
  const HeatmapCell({
    required this.day,
    required this.durationSeconds,
    required this.level,
  });

  final CalendarDay day;
  final int durationSeconds;

  /// Intensity from 0 (no reading) through 4 (strongest day).
  final int level;

  @override
  bool operator ==(Object other) {
    return other is HeatmapCell &&
        other.day == day &&
        other.durationSeconds == durationSeconds &&
        other.level == level;
  }

  @override
  int get hashCode => Object.hash(day, durationSeconds, level);

  @override
  String toString() => 'HeatmapCell($day, ${durationSeconds}s, level $level)';
}

/// A recent stored reading session with its resolved stored book title.
class RecentReadingSession {
  const RecentReadingSession({
    required this.id,
    required this.bookId,
    required this.title,
    required this.startedAt,
    required this.endedAt,
    required this.durationSeconds,
    this.coverPath,
  });

  final String id;
  final String bookId;
  final String title;
  final String? coverPath;
  final DateTime startedAt;
  final DateTime endedAt;
  final int durationSeconds;

  @override
  bool operator ==(Object other) {
    return other is RecentReadingSession &&
        other.id == id &&
        other.bookId == bookId &&
        other.title == title &&
        other.coverPath == coverPath &&
        other.startedAt == startedAt &&
        other.endedAt == endedAt &&
        other.durationSeconds == durationSeconds;
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    title,
    coverPath,
    startedAt,
    endedAt,
    durationSeconds,
  );
}

/// Time spent in one local time-of-day bucket for the selected range.
class TimeOfDayStat {
  const TimeOfDayStat({
    required this.label,
    required this.rangeLabel,
    required this.startHour,
    required this.endHour,
    required this.durationSeconds,
    required this.sessionCount,
    required this.share,
  });

  final String label;
  final String rangeLabel;
  final int startHour;
  final int endHour;
  final int durationSeconds;
  final int sessionCount;

  /// Fraction from 0 through 1 of the selected range total.
  final double share;

  @override
  bool operator ==(Object other) {
    return other is TimeOfDayStat &&
        other.label == label &&
        other.rangeLabel == rangeLabel &&
        other.startHour == startHour &&
        other.endHour == endHour &&
        other.durationSeconds == durationSeconds &&
        other.sessionCount == sessionCount &&
        other.share == share;
  }

  @override
  int get hashCode => Object.hash(
    label,
    rangeLabel,
    startHour,
    endHour,
    durationSeconds,
    sessionCount,
    share,
  );
}

/// Computes the 0-4 intensity bucket for a heatmap day.
int computeHeatmapLevel(int durationSeconds, int maxDurationSeconds) {
  if (durationSeconds <= 0 || maxDurationSeconds <= 0) return 0;
  final ratio = durationSeconds / maxDurationSeconds;
  if (ratio >= 0.75) return 4;
  if (ratio >= 0.5) return 3;
  if (ratio >= 0.25) return 2;
  return 1;
}

/// Computed local reading statistics for one range and all recorded history.
class StatisticsSnapshot {
  factory StatisticsSnapshot({
    required StatisticsRange range,
    required CalendarDay from,
    required CalendarDay to,
    required int totalSeconds,
    required int sessionCount,
    required int averageSessionSeconds,
    required DailyStat? bestDay,
    required int currentStreakDays,
    required int longestStreakDays,
    required List<DailyStat> daily,
    required List<BookStat> books,
    required bool hasReadingHistory,
    int previousPeriodSeconds = 0,
    List<StreakDay> streakDays = const [],
    List<HeatmapCell> heatmap = const [],
    List<RecentReadingSession> recentSessions = const [],
    List<TimeOfDayStat> timeOfDay = const [],
  }) {
    return StatisticsSnapshot._(
      range: range,
      from: from,
      to: to,
      totalSeconds: totalSeconds,
      sessionCount: sessionCount,
      averageSessionSeconds: averageSessionSeconds,
      bestDay: bestDay,
      currentStreakDays: currentStreakDays,
      longestStreakDays: longestStreakDays,
      daily: List.unmodifiable(daily),
      books: List.unmodifiable(books),
      hasReadingHistory: hasReadingHistory,
      previousPeriodSeconds: previousPeriodSeconds,
      streakDays: List.unmodifiable(streakDays),
      heatmap: List.unmodifiable(heatmap),
      recentSessions: List.unmodifiable(recentSessions),
      timeOfDay: List.unmodifiable(timeOfDay),
    );
  }

  const StatisticsSnapshot._({
    required this.range,
    required this.from,
    required this.to,
    required this.totalSeconds,
    required this.sessionCount,
    required this.averageSessionSeconds,
    required this.bestDay,
    required this.currentStreakDays,
    required this.longestStreakDays,
    required this.daily,
    required this.books,
    required this.hasReadingHistory,
    required this.previousPeriodSeconds,
    required this.streakDays,
    required this.heatmap,
    required this.recentSessions,
    required this.timeOfDay,
  });

  final StatisticsRange range;
  final CalendarDay from;
  final CalendarDay to;
  final int totalSeconds;
  final int sessionCount;
  final int averageSessionSeconds;
  final DailyStat? bestDay;
  final int currentStreakDays;
  final int longestStreakDays;
  final List<DailyStat> daily;
  final List<BookStat> books;
  final bool hasReadingHistory;
  final int previousPeriodSeconds;
  final List<StreakDay> streakDays;
  final List<HeatmapCell> heatmap;
  final List<RecentReadingSession> recentSessions;
  final List<TimeOfDayStat> timeOfDay;

  int get deltaSeconds => totalSeconds - previousPeriodSeconds;

  @override
  bool operator ==(Object other) {
    return other is StatisticsSnapshot &&
        other.range == range &&
        other.from == from &&
        other.to == to &&
        other.totalSeconds == totalSeconds &&
        other.sessionCount == sessionCount &&
        other.averageSessionSeconds == averageSessionSeconds &&
        other.bestDay == bestDay &&
        other.currentStreakDays == currentStreakDays &&
        other.longestStreakDays == longestStreakDays &&
        _listEquals(other.daily, daily) &&
        _listEquals(other.books, books) &&
        other.hasReadingHistory == hasReadingHistory &&
        other.previousPeriodSeconds == previousPeriodSeconds &&
        _listEquals(other.streakDays, streakDays) &&
        _listEquals(other.heatmap, heatmap) &&
        _listEquals(other.recentSessions, recentSessions) &&
        _listEquals(other.timeOfDay, timeOfDay);
  }

  @override
  int get hashCode => Object.hash(
    range,
    from,
    to,
    totalSeconds,
    sessionCount,
    averageSessionSeconds,
    bestDay,
    currentStreakDays,
    longestStreakDays,
    Object.hashAll(daily),
    Object.hashAll(books),
    hasReadingHistory,
    previousPeriodSeconds,
    Object.hashAll(streakDays),
    Object.hashAll(heatmap),
    Object.hashAll(recentSessions),
    Object.hashAll(timeOfDay),
  );

  @override
  String toString() =>
      'StatisticsSnapshot(range: ${range.shortLabel}, from: $from, to: $to, '
      'totalSeconds: $totalSeconds, sessionCount: $sessionCount, '
      'currentStreakDays: $currentStreakDays, '
      'longestStreakDays: $longestStreakDays)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
