import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/stats/presentation/statistics_format.dart';

void main() {
  test('formats reading durations from zero through hours and minutes', () {
    expect(formatReadingDuration(0), '0m');
    expect(formatReadingDuration(-10), '0m');
    expect(formatReadingDuration(1), '<1m');
    expect(formatReadingDuration(59), '<1m');
    expect(formatReadingDuration(60), '1m');
    expect(formatReadingDuration(2700), '45m');
    expect(formatReadingDuration(3599), '59m');
    expect(formatReadingDuration(3600), '1h');
    expect(formatReadingDuration(7200), '2h');
    expect(formatReadingDuration(45960), '12h 46m');
    expect(formatReadingDuration(86399), '23h 59m');
    expect(formatReadingDuration(86400), '24h');
  });

  test('formats day and session counts with singular and plural labels', () {
    expect(formatDayCount(0), '0 days');
    expect(formatDayCount(1), '1 day');
    expect(formatDayCount(2), '2 days');
    expect(formatDayCount(30), '30 days');

    expect(formatSessionCount(0), '0 sessions');
    expect(formatSessionCount(1), '1 session');
    expect(formatSessionCount(5), '5 sessions');
  });

  test('formats local dates, months, weekdays and year boundaries', () {
    expect(formatStatisticsDate(DateTime(2026, 12, 4)), 'Fri, 4 Dec');
    expect(formatShortDate(DateTime(2026, 12, 4)), '4 Dec');
    expect(formatStatisticsDate(DateTime(2026, 1, 3)), 'Sat, 3 Jan');
    expect(formatShortDate(DateTime(2026, 1, 3)), '3 Jan');
    expect(formatStatisticsDate(DateTime(2026, 12, 31)), 'Thu, 31 Dec');
    expect(formatShortDate(DateTime(2025, 12, 31)), '31 Dec');
    expect(formatStatisticsDate(DateTime(2026, 1, 1)), 'Thu, 1 Jan');

    final local = DateTime(2026, 12, 4, 23, 45);
    expect(formatStatisticsDate(local.toUtc()), 'Fri, 4 Dec');
    expect(formatShortDate(local.toUtc()), '4 Dec');
  });
}
