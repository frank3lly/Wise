import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/stats/domain/statistics.dart';

void main() {
  group('CalendarDay', () {
    test('validates real calendar dates', () {
      expect(() => CalendarDay(2024, 2, 29), returnsNormally);
      expect(() => CalendarDay(2025, 2, 29), throwsArgumentError);
      expect(() => CalendarDay(2026, 0, 1), throwsArgumentError);
      expect(() => CalendarDay(2026, 13, 1), throwsArgumentError);
      expect(() => CalendarDay(2026, 1, 0), throwsArgumentError);
      expect(() => CalendarDay(2026, 1, 32), throwsArgumentError);
      expect(() => CalendarDay(2026, 4, 31), throwsArgumentError);
      expect(() => CalendarDay(2026, 1, 1), returnsNormally);
    });

    test('converts DateTimes using the local calendar date', () {
      final local = DateTime(2026, 5, 6, 23, 30);
      final day = CalendarDay.fromDateTime(local);
      expect(day, CalendarDay(2026, 5, 6));
      expect(CalendarDay.fromDateTime(local.toUtc()), day);

      final midnight = day.toLocalDateTime();
      expect(midnight, DateTime(2026, 5, 6));
      expect(midnight.year, 2026);
      expect(midnight.month, 5);
      expect(midnight.day, 6);
      expect(midnight.hour, 0);
      expect(midnight.isUtc, isFalse);
    });

    test(
      'adds days across month, year, leap and daylight-saving boundaries',
      () {
        expect(CalendarDay(2026, 1, 31).addDays(1), CalendarDay(2026, 2, 1));
        expect(CalendarDay(2025, 12, 31).addDays(1), CalendarDay(2026, 1, 1));
        expect(CalendarDay(2024, 2, 28).addDays(1), CalendarDay(2024, 2, 29));
        expect(CalendarDay(2024, 2, 29).addDays(1), CalendarDay(2024, 3, 1));
        expect(CalendarDay(2025, 2, 28).addDays(1), CalendarDay(2025, 3, 1));
        expect(CalendarDay(2024, 3, 1).addDays(-1), CalendarDay(2024, 2, 29));
        expect(CalendarDay(2026, 3, 31).addDays(-31), CalendarDay(2026, 2, 28));

        final afterSpring = CalendarDay(2026, 3, 8).addDays(1);
        expect(afterSpring, CalendarDay(2026, 3, 9));
        expect(afterSpring.toLocalDateTime().hour, 0);
        final afterAutumn = CalendarDay(2026, 11, 1).addDays(1);
        expect(afterAutumn, CalendarDay(2026, 11, 2));
        expect(afterAutumn.toLocalDateTime().hour, 0);
      },
    );

    test('orders, compares, hashes and formats dates', () {
      final early = CalendarDay(2026, 2, 3);
      final middle = CalendarDay(2026, 2, 4);
      final late = CalendarDay(2027, 1, 1);

      expect(early < middle, isTrue);
      expect(middle <= middle, isTrue);
      expect(late > middle, isTrue);
      expect(late >= late, isTrue);
      expect(early.compareTo(middle), lessThan(0));
      expect(late.compareTo(early), greaterThan(0));
      expect(early.isBefore(middle), isTrue);
      expect(late.isAfter(early), isTrue);

      final same = CalendarDay(2026, 2, 3);
      expect(early, same);
      expect(early.hashCode, same.hashCode);
      expect(early < same, isFalse);
      expect(early, isNot(middle));
      expect(early.toString(), '2026-02-03');
      expect(CalendarDay(999, 1, 1).toString(), '0999-01-01');
    });
  });

  test('StatisticsRange exposes days and labels', () {
    expect(StatisticsRange.defaultRange, StatisticsRange.thirty);
    expect(
      [for (final range in StatisticsRange.values) range.days],
      [7, 30, 90],
    );
    expect(
      [for (final range in StatisticsRange.values) range.shortLabel],
      ['7d', '30d', '90d'],
    );
    expect(
      [for (final range in StatisticsRange.values) range.longLabel],
      ['Last 7 days', 'Last 30 days', 'Last 90 days'],
    );
  });

  test(
    'value types support equality and unmodifiable daily and book lists',
    () {
      final day = DailyStat(
        day: CalendarDay(2026, 2, 3),
        durationSeconds: 60,
        sessionCount: 1,
      );
      final lastReadAt = DateTime.utc(2026, 2, 3, 10);
      final books = [
        BookStat(
          bookId: 'book',
          title: 'Book',
          durationSeconds: 60,
          sessionCount: 1,
          lastReadAt: lastReadAt,
        ),
      ];
      final snapshot = StatisticsSnapshot(
        range: StatisticsRange.seven,
        from: CalendarDay(2026, 2, 3),
        to: CalendarDay(2026, 2, 9),
        totalSeconds: 60,
        sessionCount: 1,
        averageSessionSeconds: 60,
        bestDay: day,
        currentStreakDays: 1,
        longestStreakDays: 1,
        daily: [day],
        books: books,
        hasReadingHistory: true,
      );
      final duplicate = StatisticsSnapshot(
        range: StatisticsRange.seven,
        from: CalendarDay(2026, 2, 3),
        to: CalendarDay(2026, 2, 9),
        totalSeconds: 60,
        sessionCount: 1,
        averageSessionSeconds: 60,
        bestDay: day,
        currentStreakDays: 1,
        longestStreakDays: 1,
        daily: [day],
        books: books,
        hasReadingHistory: true,
      );

      expect(snapshot, duplicate);
      expect(snapshot.hashCode, duplicate.hashCode);
      expect(snapshot.daily, [day]);
      expect(snapshot.books, books);
      expect(() => snapshot.daily.add(day), throwsUnsupportedError);
      expect(() => snapshot.books.clear(), throwsUnsupportedError);
      expect(snapshot.books.single.lastReadAt, lastReadAt);
    },
  );
}
