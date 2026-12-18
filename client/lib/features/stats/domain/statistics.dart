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
        other.hasReadingHistory == hasReadingHistory;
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
