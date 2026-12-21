import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/stats/data/statistics_repository.dart';
import 'package:wise/features/stats/domain/statistics.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late BookRepository books;
  late StatisticsRepository repository;
  late DateTime fixedNow;

  setUp(() {
    database = openTestDatabase();
    fixedNow = DateTime(2026, 12, 4, 12);
    books = BookRepository(database, clock: () => fixedNow.toUtc());
    repository = StatisticsRepository(database, clock: () => fixedNow.toUtc());
  });

  tearDown(() => database.close());

  Future<void> seedBook(String id, String title) {
    return books.insertImportedBook(
      id: id,
      title: title,
      format: BookFormat.pdf,
      fileHash: id.padRight(64, '0').substring(0, 64),
      fileSize: 100,
      filePath: 'books/$id.pdf',
    );
  }

  Future<void> seedSession({
    required String id,
    required String bookId,
    required DateTime startedAtLocal,
    required int durationSeconds,
  }) async {
    final startedAt = startedAtLocal.toUtc();
    await database
        .into(database.readingSessionEntries)
        .insert(
          ReadingSessionEntriesCompanion.insert(
            id: id,
            bookId: bookId,
            startedAt: startedAt,
            endedAt: startedAt.add(Duration(seconds: durationSeconds)),
            durationSeconds: durationSeconds,
            createdAt: fixedNow.toUtc(),
            updatedAt: fixedNow.toUtc(),
          ),
        );
  }

  test('computes previous-period delta and ordered recent sessions', () async {
    await seedBook('book', 'The Quiet Slope');
    final now = DateTime(2026, 12, 4, 12);
    // Selected 7d range: 28 Nov - 4 Dec.
    await seedSession(
      id: 'prev-1',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 11, 24, 9),
      durationSeconds: 600,
    );
    await seedSession(
      id: 'current-old',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 11, 29, 9),
      durationSeconds: 300,
    );
    await seedSession(
      id: 'current-new',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 3, 9),
      durationSeconds: 900,
    );

    final snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );

    expect(snapshot.previousPeriodSeconds, 600);
    expect(snapshot.totalSeconds, 1200);
    expect(snapshot.deltaSeconds, 600);
    expect(snapshot.recentSessions.map((session) => session.id), [
      'current-new',
      'current-old',
      'prev-1',
    ]);
    expect(snapshot.recentSessions.first.title, 'The Quiet Slope');
    expect(snapshot.recentSessions.first.durationSeconds, 900);
  });

  test('heatmap buckets 112 days ending today and levels scale 0-4', () async {
    await seedBook('book', 'Book');
    final now = DateTime(2026, 12, 4, 12);
    await seedSession(
      id: 'max-day',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 3600,
    );
    await seedSession(
      id: 'mid-day',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 3, 9),
      durationSeconds: 1800,
    );
    await seedSession(
      id: 'low-day',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 2, 9),
      durationSeconds: 800,
    );
    final start = CalendarDay(2026, 12, 4).addDays(-111);
    await seedSession(
      id: 'heatmap-start',
      bookId: 'book',
      startedAtLocal: start.toLocalDateTime().add(const Duration(hours: 9)),
      durationSeconds: 600,
    );

    final snapshot = await repository.getStatistics(
      range: StatisticsRange.thirty,
      now: now,
    );

    expect(snapshot.heatmap, hasLength(112));
    expect(snapshot.heatmap.first.day, start);
    expect(snapshot.heatmap.last.day, CalendarDay(2026, 12, 4));
    expect(snapshot.heatmap.last.level, 4);
    expect(snapshot.heatmap[snapshot.heatmap.length - 2].level, 3);
    expect(snapshot.heatmap[snapshot.heatmap.length - 3].level, 1);
    expect(computeHeatmapLevel(0, 100), 0);
    expect(computeHeatmapLevel(100, 100), 4);
    expect(computeHeatmapLevel(10, 100), 1);
  });

  test(
    'time-of-day buckets use local start hour and sum range shares',
    () async {
      await seedBook('book', 'Book');
      final now = DateTime(2026, 12, 4, 12);
      await seedSession(
        id: 'morning',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 12, 4, 7),
        durationSeconds: 600,
      );
      await seedSession(
        id: 'midday',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 12, 4, 13),
        durationSeconds: 300,
      );
      await seedSession(
        id: 'evening',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 12, 3, 20),
        durationSeconds: 200,
      );
      await seedSession(
        id: 'night',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 12, 3, 23),
        durationSeconds: 100,
      );
      await seedSession(
        id: 'outside',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 10, 1, 7),
        durationSeconds: 5000,
      );

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: now,
      );

      expect(snapshot.timeOfDay.map((bucket) => bucket.label), [
        'Morning',
        'Afternoon',
        'Evening',
        'Night',
      ]);
      expect(snapshot.timeOfDay.map((bucket) => bucket.durationSeconds), [
        600,
        300,
        200,
        100,
      ]);
      expect(snapshot.timeOfDay.first.share, closeTo(600 / 1200, 1e-9));
      expect(
        snapshot.timeOfDay.fold<double>(0, (sum, bucket) => sum + bucket.share),
        closeTo(1.0, 1e-9),
      );
    },
  );

  test('streak strip covers 14 days, marks today and reading days', () async {
    await seedBook('book', 'Book');
    final now = DateTime(2026, 12, 4, 12);
    await seedSession(
      id: 'today',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 60,
    );
    await seedSession(
      id: 'old',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 11, 21, 9),
      durationSeconds: 60,
    );

    final snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );

    expect(snapshot.streakDays, hasLength(14));
    expect(snapshot.streakDays.first.day, CalendarDay(2026, 11, 21));
    expect(snapshot.streakDays.first.hasReading, isTrue);
    expect(snapshot.streakDays.last.day, CalendarDay(2026, 12, 4));
    expect(snapshot.streakDays.last.isToday, isTrue);
    expect(snapshot.streakDays.last.hasReading, isTrue);
  });
}
