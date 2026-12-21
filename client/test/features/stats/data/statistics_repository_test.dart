import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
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
    fixedNow = DateTime(2026, 3, 15, 12);
    books = BookRepository(database, clock: () => fixedNow.toUtc());
    repository = StatisticsRepository(database, clock: () => fixedNow.toUtc());
  });

  tearDown(() => database.close());

  Future<void> seedBook({
    required String id,
    required String title,
    bool deleted = false,
  }) async {
    await books.insertImportedBook(
      id: id,
      title: title,
      format: BookFormat.pdf,
      fileHash: id.padRight(64, '0').substring(0, 64),
      fileSize: 100,
      filePath: 'books/$id.pdf',
    );
    if (deleted) {
      await books.softDelete(id);
    }
  }

  Future<void> seedSession({
    required String id,
    required String bookId,
    required DateTime startedAtLocal,
    required int durationSeconds,
    DateTime? deletedAt,
  }) async {
    final startedAt = startedAtLocal.toUtc();
    final endedAt = startedAt.add(
      Duration(seconds: durationSeconds > 0 ? durationSeconds : 0),
    );
    await database
        .into(database.readingSessionEntries)
        .insert(
          ReadingSessionEntriesCompanion.insert(
            id: id,
            bookId: bookId,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            createdAt: fixedNow.toUtc(),
            updatedAt: fixedNow.toUtc(),
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> waitUntil(bool Function() condition) async {
    for (var attempt = 0; attempt < 200; attempt++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('Condition was not met in time.');
  }

  test('empty data returns zeroed snapshots for every range', () async {
    for (final range in StatisticsRange.values) {
      final snapshot = await repository.getStatistics(range: range);

      expect(snapshot.range, range);
      expect(snapshot.to, CalendarDay(2026, 3, 15));
      expect(snapshot.from, snapshot.to.addDays(-(range.days - 1)));
      expect(snapshot.totalSeconds, 0);
      expect(snapshot.sessionCount, 0);
      expect(snapshot.averageSessionSeconds, 0);
      expect(snapshot.bestDay, isNull);
      expect(snapshot.currentStreakDays, 0);
      expect(snapshot.longestStreakDays, 0);
      expect(snapshot.books, isEmpty);
      expect(snapshot.hasReadingHistory, isFalse);
      expect(snapshot.daily, hasLength(range.days));
      expect(snapshot.daily.first.day, snapshot.from);
      expect(snapshot.daily.last.day, snapshot.to);
      expect(
        snapshot.daily.every(
          (stat) => stat.durationSeconds == 0 && stat.sessionCount == 0,
        ),
        isTrue,
      );
    }
  });

  test(
    'range totals include both edges, exclude outside days and round average',
    () async {
      await seedBook(id: 'book', title: 'Book');
      final now = DateTime(2026, 2, 10, 12);
      await seedSession(
        id: 'before',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 3, 23),
        durationSeconds: 600,
      );
      await seedSession(
        id: 'first',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 4, 0),
        durationSeconds: 100,
      );
      await seedSession(
        id: 'last',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 10, 23, 30),
        durationSeconds: 101,
      );
      await seedSession(
        id: 'after',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 11, 0),
        durationSeconds: 1000,
      );

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: now,
      );

      expect(snapshot.totalSeconds, 201);
      expect(snapshot.sessionCount, 2);
      expect(snapshot.averageSessionSeconds, 101);
      expect(snapshot.from, CalendarDay(2026, 2, 4));
      expect(snapshot.to, CalendarDay(2026, 2, 10));
      expect(snapshot.bestDay?.day, CalendarDay(2026, 2, 10));
      expect(snapshot.bestDay?.durationSeconds, 101);
      expect(snapshot.daily, hasLength(7));
      expect(snapshot.daily.first.day, CalendarDay(2026, 2, 4));
      expect(snapshot.daily.first.durationSeconds, 100);
      expect(snapshot.daily.first.sessionCount, 1);
      expect(snapshot.daily.last.durationSeconds, 101);
      expect(snapshot.daily.last.sessionCount, 1);
      expect(
        snapshot.daily.map((stat) => stat.day),
        isNot(contains(CalendarDay(2026, 2, 3))),
      );
      expect(
        snapshot.daily.map((stat) => stat.day),
        isNot(contains(CalendarDay(2026, 2, 11))),
      );
    },
  );

  test('best day sums a day and chooses the earlier day on a tie', () async {
    await seedBook(id: 'book', title: 'Book');
    final now = DateTime(2026, 2, 10, 12);
    await seedSession(
      id: 's1',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 2, 5, 9),
      durationSeconds: 100,
    );
    await seedSession(
      id: 's2',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 2, 5, 10),
      durationSeconds: 200,
    );
    await seedSession(
      id: 's3',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 2, 7, 9),
      durationSeconds: 300,
    );
    await seedSession(
      id: 's4',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 2, 8, 9),
      durationSeconds: 50,
    );

    final snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );

    expect(snapshot.totalSeconds, 650);
    expect(snapshot.sessionCount, 4);
    expect(snapshot.bestDay?.day, CalendarDay(2026, 2, 5));
    expect(snapshot.bestDay?.durationSeconds, 300);
    expect(snapshot.bestDay?.sessionCount, 2);
    final fifth = snapshot.daily.firstWhere(
      (stat) => stat.day == CalendarDay(2026, 2, 5),
    );
    expect(fifth.durationSeconds, 300);
    expect(fifth.sessionCount, 2);
  });

  test(
    'daily series attributes local midnight segments to their local day',
    () async {
      await seedBook(id: 'book', title: 'Book');
      final sessionRepository = ReadingSessionRepository(
        database,
        clock: () => fixedNow.toUtc(),
      );
      await sessionRepository.recordSegment(
        bookId: 'book',
        startedAt: DateTime(2026, 2, 6, 23, 50),
        endedAt: DateTime(2026, 2, 7, 0, 10),
      );
      await seedSession(
        id: 'midnight',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 6),
        durationSeconds: 30,
      );
      final now = DateTime(2026, 2, 7, 12);

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: now,
      );

      expect(snapshot.daily, hasLength(7));
      expect(snapshot.daily.first.day, CalendarDay(2026, 2, 1));
      expect(snapshot.daily.last.day, CalendarDay(2026, 2, 7));
      final fifth = snapshot.daily.firstWhere(
        (stat) => stat.day == CalendarDay(2026, 2, 5),
      );
      final sixth = snapshot.daily.firstWhere(
        (stat) => stat.day == CalendarDay(2026, 2, 6),
      );
      final seventh = snapshot.daily.firstWhere(
        (stat) => stat.day == CalendarDay(2026, 2, 7),
      );
      expect(fifth.durationSeconds, 0);
      expect(fifth.sessionCount, 0);
      expect(sixth.durationSeconds, 630);
      expect(sixth.sessionCount, 2);
      expect(seventh.durationSeconds, 600);
      expect(seventh.sessionCount, 1);
      expect(snapshot.totalSeconds, 1230);
      expect(snapshot.sessionCount, 3);
      expect(snapshot.bestDay?.day, CalendarDay(2026, 2, 6));
    },
  );

  test(
    'per-book totals group, order and keep tombstoned book history',
    () async {
      await seedBook(id: 'book-big', title: 'Big Book');
      await seedBook(id: 'book-a', title: 'Alpha');
      await seedBook(id: 'book-b', title: 'alpha');
      await seedBook(id: 'book-z', title: 'Zeta');
      await seedBook(id: 'removed', title: 'Removed Title');
      final now = DateTime(2026, 2, 10, 12);

      await seedSession(
        id: 'big-1',
        bookId: 'book-big',
        startedAtLocal: DateTime(2026, 2, 5, 9),
        durationSeconds: 200,
      );
      await seedSession(
        id: 'big-2',
        bookId: 'book-big',
        startedAtLocal: DateTime(2026, 2, 6, 9),
        durationSeconds: 400,
      );
      await seedSession(
        id: 'a-1',
        bookId: 'book-a',
        startedAtLocal: DateTime(2026, 2, 7, 9),
        durationSeconds: 300,
      );
      await seedSession(
        id: 'a-outside',
        bookId: 'book-a',
        startedAtLocal: DateTime(2026, 2, 11, 9),
        durationSeconds: 1000,
      );
      await seedSession(
        id: 'b-1',
        bookId: 'book-b',
        startedAtLocal: DateTime(2026, 2, 8, 9),
        durationSeconds: 300,
      );
      await seedSession(
        id: 'z-1',
        bookId: 'book-z',
        startedAtLocal: DateTime(2026, 2, 9, 9),
        durationSeconds: 300,
      );
      await seedSession(
        id: 'removed-1',
        bookId: 'removed',
        startedAtLocal: DateTime(2026, 2, 10, 9),
        durationSeconds: 450,
      );
      await books.softDelete('removed');

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: now,
      );

      expect(snapshot.books.map((book) => book.bookId), [
        'book-big',
        'removed',
        'book-a',
        'book-b',
        'book-z',
      ]);
      expect(snapshot.books.map((book) => book.title), [
        'Big Book',
        'Removed Title',
        'Alpha',
        'alpha',
        'Zeta',
      ]);
      expect(snapshot.books.map((book) => book.durationSeconds), [
        600,
        450,
        300,
        300,
        300,
      ]);
      expect(snapshot.books.map((book) => book.sessionCount), [2, 1, 1, 1, 1]);
      expect(
        snapshot.books[0].lastReadAt,
        DateTime(2026, 2, 6, 9).toUtc().add(const Duration(seconds: 400)),
      );
      expect(snapshot.books[0].lastReadAt!.isUtc, isTrue);
      expect(
        snapshot.books[2].lastReadAt,
        DateTime(2026, 2, 7, 9).toUtc().add(const Duration(seconds: 300)),
      );
      expect(snapshot.totalSeconds, 1950);
      expect(snapshot.sessionCount, 6);
    },
  );

  test(
    'streaks use all history while range totals use only the selected range',
    () async {
      await seedBook(id: 'book', title: 'Book');
      final now = DateTime(2026, 3, 15, 12);
      for (var day = 1; day <= 5; day++) {
        await seedSession(
          id: 'old-$day',
          bookId: 'book',
          startedAtLocal: DateTime(2026, 3, day, 9),
          durationSeconds: 60,
        );
      }
      for (final day in [13, 14, 15]) {
        await seedSession(
          id: 'recent-$day',
          bookId: 'book',
          startedAtLocal: DateTime(2026, 3, day, 9),
          durationSeconds: 60,
        );
      }

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: now,
      );

      expect(snapshot.from, CalendarDay(2026, 3, 9));
      expect(snapshot.to, CalendarDay(2026, 3, 15));
      expect(snapshot.totalSeconds, 180);
      expect(snapshot.sessionCount, 3);
      expect(snapshot.currentStreakDays, 3);
      expect(snapshot.longestStreakDays, 5);
      expect(snapshot.hasReadingHistory, isTrue);
    },
  );

  test('current streak uses today or yesterday and otherwise resets to zero', () async {
    await seedBook(id: 'book', title: 'Book');
    final now = DateTime(2026, 3, 15, 12);

    await seedSession(
      id: 'yesterday-1',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 13, 9),
      durationSeconds: 60,
    );
    await seedSession(
      id: 'yesterday-2',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 14, 9),
      durationSeconds: 60,
    );
    var snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );
    expect(snapshot.currentStreakDays, 2);
    expect(snapshot.longestStreakDays, 2);

    await seedSession(
      id: 'today',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 9),
      durationSeconds: 60,
    );
    snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );
    expect(snapshot.currentStreakDays, 3);

    await database.customStatement(
      "DELETE FROM reading_sessions WHERE id IN ('yesterday-1', 'yesterday-2')",
    );
    await seedSession(
      id: 'gap-day',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 13, 9),
      durationSeconds: 60,
    );
    snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );
    expect(snapshot.currentStreakDays, 1);
    expect(snapshot.longestStreakDays, 1);

    await database.customStatement(
      "DELETE FROM reading_sessions WHERE id = 'today'",
    );
    snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );
    expect(snapshot.currentStreakDays, 0);
    expect(snapshot.longestStreakDays, 1);
  });

  test(
    'hasReadingHistory stays true when the selected range is empty',
    () async {
      await seedBook(id: 'book', title: 'Book');
      await seedSession(
        id: 'old',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 2, 1, 9),
        durationSeconds: 60,
      );

      final snapshot = await repository.getStatistics(
        range: StatisticsRange.seven,
        now: DateTime(2026, 3, 15, 12),
      );

      expect(snapshot.totalSeconds, 0);
      expect(snapshot.sessionCount, 0);
      expect(snapshot.averageSessionSeconds, 0);
      expect(snapshot.bestDay, isNull);
      expect(snapshot.books, isEmpty);
      expect(snapshot.daily, hasLength(7));
      expect(snapshot.daily.every((stat) => stat.durationSeconds == 0), isTrue);
      expect(snapshot.hasReadingHistory, isTrue);
      expect(snapshot.currentStreakDays, 0);
      expect(snapshot.longestStreakDays, 1);
    },
  );

  test('ignores zero, negative and tombstoned sessions', () async {
    await seedBook(id: 'book', title: 'Book');
    final now = DateTime(2026, 3, 15, 12);
    await seedSession(
      id: 'positive',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 9),
      durationSeconds: 60,
    );
    await seedSession(
      id: 'zero',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 10),
      durationSeconds: 0,
    );
    await seedSession(
      id: 'negative',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 14, 9),
      durationSeconds: -30,
    );
    await seedSession(
      id: 'tombstoned',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 11),
      durationSeconds: 120,
      deletedAt: now.toUtc(),
    );

    final snapshot = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );

    expect(snapshot.totalSeconds, 60);
    expect(snapshot.sessionCount, 1);
    expect(snapshot.averageSessionSeconds, 60);
    expect(snapshot.bestDay?.day, CalendarDay(2026, 3, 15));
    expect(snapshot.bestDay?.durationSeconds, 60);
    expect(snapshot.books.single.durationSeconds, 60);
    expect(snapshot.books.single.sessionCount, 1);
    expect(snapshot.hasReadingHistory, isTrue);

    await database.customStatement('DELETE FROM reading_sessions');
    await seedSession(
      id: 'only-zero',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 10),
      durationSeconds: 0,
    );
    await seedSession(
      id: 'only-negative',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 14, 9),
      durationSeconds: -30,
    );
    await seedSession(
      id: 'only-tombstone',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 11),
      durationSeconds: 120,
      deletedAt: now.toUtc(),
    );
    final ignored = await repository.getStatistics(
      range: StatisticsRange.seven,
      now: now,
    );
    expect(ignored.totalSeconds, 0);
    expect(ignored.sessionCount, 0);
    expect(ignored.bestDay, isNull);
    expect(ignored.books, isEmpty);
    expect(ignored.hasReadingHistory, isFalse);
  });

  test('pure aggregation skips unresolved books in per-book output', () async {
    await seedBook(id: 'book', title: 'Known');
    await seedSession(
      id: 'session',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 3, 15, 9),
      durationSeconds: 60,
    );
    final sessionRows = await database
        .select(database.readingSessionEntries)
        .get();
    final bookRows = await database.select(database.books).get();
    final orphan = sessionRows.single.copyWith(bookId: 'missing-book');

    final snapshot = aggregateStatistics(
      sessions: [sessionRows.single, orphan],
      books: bookRows,
      now: fixedNow,
      range: StatisticsRange.seven,
    );

    expect(snapshot.totalSeconds, 120);
    expect(snapshot.sessionCount, 2);
    expect(snapshot.books, hasLength(1));
    expect(snapshot.books.single.bookId, 'book');
    expect(snapshot.books.single.durationSeconds, 60);
  });

  test(
    'watchStatistics updates for new sessions and book title changes',
    () async {
      await seedBook(id: 'book', title: 'Original');
      final now = DateTime(2026, 3, 15, 12);
      final values = <StatisticsSnapshot>[];
      final errors = <Object>[];
      final subscription = repository
          .watchStatistics(range: StatisticsRange.seven, now: now)
          .listen(values.add, onError: errors.add);
      addTearDown(subscription.cancel);

      await waitUntil(() => values.isNotEmpty);
      expect(values.last.totalSeconds, 0);

      final sessionRepository = ReadingSessionRepository(
        database,
        clock: () => now.toUtc(),
      );
      await sessionRepository.recordSegment(
        bookId: 'book',
        startedAt: DateTime(2026, 3, 15, 11, 59),
        endedAt: DateTime(2026, 3, 15, 12),
      );
      await waitUntil(() => values.last.totalSeconds == 60);
      expect(values.last.sessionCount, 1);
      expect(values.last.books.single.title, 'Original');

      await (database.update(database.books)
            ..where((book) => book.id.equals('book')))
          .write(const BooksCompanion(title: Value('Renamed')));
      await waitUntil(
        () =>
            values.last.books.isNotEmpty &&
            values.last.books.single.title == 'Renamed',
      );
      expect(errors, isEmpty);
    },
  );

  test(
    'statisticsProvider watches the repository for the selected range',
    () async {
      await seedBook(id: 'book', title: 'Book');
      final container = ProviderContainer(
        overrides: [statisticsRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        statisticsProvider(StatisticsRange.seven),
        (_, _) {},
      );
      addTearDown(subscription.close);

      await waitUntil(
        () =>
            container.read(statisticsProvider(StatisticsRange.seven)).hasValue,
      );
      final initial = container
          .read(statisticsProvider(StatisticsRange.seven))
          .requireValue;
      expect(initial.range, StatisticsRange.seven);
      expect(initial.totalSeconds, 0);
    },
  );
}
