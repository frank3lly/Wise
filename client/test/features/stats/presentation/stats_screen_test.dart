import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/presentation/widgets/book_cover.dart';
import 'package:wise/features/stats/data/statistics_repository.dart';
import 'package:wise/features/stats/domain/statistics.dart';
import 'package:wise/features/stats/presentation/stats_screen.dart';
import 'package:wise/features/stats/presentation/widgets/journey_slope_chart.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late DateTime fixedNow;
  late BookRepository books;
  late StatisticsRepository statisticsRepository;

  setUp(() {
    database = openTestDatabase();
    fixedNow = DateTime(2026, 12, 4, 12);
    books = BookRepository(database, clock: () => fixedNow.toUtc());
    statisticsRepository = StatisticsRepository(
      database,
      clock: () => fixedNow.toUtc(),
    );
  });

  tearDown(() => database.close());

  Future<void> seedBook({required String id, required String title}) {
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

  Widget app({StatisticsRepository? repository}) {
    return ProviderScope(
      overrides: [
        statisticsRepositoryProvider.overrideWithValue(
          repository ?? statisticsRepository,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: StatsScreen()),
      ),
    );
  }

  Future<void> pumpStats(
    WidgetTester tester, {
    Size size = const Size(800, 1000),
    StatisticsRepository? repository,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(repository: repository));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Finder cardText(String key, String text) {
    return find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.text(text),
    );
  }

  testWidgets('empty database shows a deliberate empty state without numbers', (
    tester,
  ) async {
    await pumpStats(tester);

    expect(find.text('No reading time yet.'), findsOneWidget);
    expect(find.text('Open a book to start counting.'), findsOneWidget);
    expect(find.textContaining('stay on this device'), findsNothing);
    expect(find.byType(StatsBarChart), findsNothing);
    expect(find.text('Total reading time'), findsNothing);
    expect(find.byKey(const ValueKey('stats-range-30')), findsNothing);
    expect(find.byKey(const ValueKey('stats-loading')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('populated snapshot shows summary, streaks, chart and books', (
    tester,
  ) async {
    await seedBook(id: 'book1', title: 'The Quiet Slope');
    await seedBook(id: 'book2', title: 'Second Book');
    await seedSession(
      id: 'b1-today',
      bookId: 'book1',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 3660,
    );
    await seedSession(
      id: 'b1-yesterday',
      bookId: 'book1',
      startedAtLocal: DateTime(2026, 12, 3, 9),
      durationSeconds: 120,
    );
    await seedSession(
      id: 'b2-today',
      bookId: 'book2',
      startedAtLocal: DateTime(2026, 12, 4, 10),
      durationSeconds: 1800,
    );
    final semantics = tester.ensureSemantics();

    await pumpStats(tester);

    expect(cardText('stats-total-time', 'Total reading time'), findsOneWidget);
    expect(cardText('stats-total-time', 'Last 30 days'), findsOneWidget);
    expect(cardText('stats-total-time', '1h 33m'), findsOneWidget);

    expect(cardText('stats-session-count', 'Sessions'), findsOneWidget);
    expect(cardText('stats-session-count', '3 sessions'), findsOneWidget);

    expect(cardText('stats-average-session', 'Avg. session'), findsOneWidget);
    expect(cardText('stats-average-session', '31m'), findsOneWidget);

    expect(cardText('stats-best-day', 'Best day'), findsOneWidget);
    expect(cardText('stats-best-day', 'Fri, 4 Dec'), findsOneWidget);
    expect(cardText('stats-best-day', '1h 31m'), findsOneWidget);

    expect(cardText('stats-current-streak', 'Current streak'), findsOneWidget);
    expect(cardText('stats-current-streak', '2 days'), findsOneWidget);
    expect(find.text('Across all reading history'), findsNothing);
    expect(cardText('stats-longest-streak', 'Longest streak'), findsOneWidget);
    expect(cardText('stats-longest-streak', '2 days'), findsOneWidget);
    expect(find.byKey(const ValueKey('streak-days')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-streak-days')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-delta')), findsOneWidget);
    expect(find.textContaining('vs previous 30d'), findsOneWidget);
    expect(find.byType(JourneySlopeChart), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-journey-section')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-heatmap-section')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('heatmap-cell-2026-12-04')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('stats-recent-sessions')), findsOneWidget);
    expect(find.text('The Quiet Slope'), findsWidgets);
    expect(find.byKey(const ValueKey('stats-time-of-day')), findsOneWidget);
    expect(find.textContaining('Morning 06–12'), findsOneWidget);

    expect(find.byKey(const ValueKey('stats-daily-section')), findsOneWidget);
    expect(cardText('stats-daily-section', 'Daily reading'), findsOneWidget);
    expect(cardText('stats-daily-section', 'Last 30 days'), findsOneWidget);
    final chart = tester.widget<StatsBarChart>(find.byType(StatsBarChart));
    expect(chart.dates, hasLength(30));
    expect(chart.dates.first, CalendarDay(2026, 11, 5));
    expect(chart.dates.last, CalendarDay(2026, 12, 4));
    expect(chart.values.last, 5460);
    expect(chart.values[28], 120);
    expect(chart.values.take(28).every((value) => value == 0), isTrue);
    expect(find.byKey(const ValueKey('stats-bar-2026-12-04')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-bar-2026-11-05')), findsOneWidget);
    expect(find.bySemanticsLabel('Fri, 4 Dec: 1h 31m'), findsOneWidget);
    expect(find.bySemanticsLabel('Thu, 5 Nov: no reading'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('no reading')), findsNWidgets(28));
    expect(find.text('5 Nov'), findsWidgets);
    expect(find.text('4 Dec'), findsWidgets);

    expect(
      find.byKey(const ValueKey('stats-per-book-section')),
      findsOneWidget,
    );
    expect(cardText('stats-per-book-section', 'Per book'), findsOneWidget);
    expect(cardText('stats-per-book-section', 'Last 30 days'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book1')),
        matching: find.text('The Quiet Slope'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book1')),
        matching: find.text('1h 3m'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book1')),
        matching: find.text('2 sessions'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book2')),
        matching: find.text('Second Book'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book2')),
        matching: find.text('30m'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-book-row-book2')),
        matching: find.text('1 session'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('stats-book-row-book1'))).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('stats-book-row-book2')))
            .dy,
      ),
    );
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('metric cards match size and recent sessions stay compact', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'Covered Book');
    for (var index = 0; index < 6; index++) {
      await seedSession(
        id: 'session-$index',
        bookId: 'book',
        startedAtLocal: DateTime(2026, 12, 4, 9, index),
        durationSeconds: 60 * (index + 1),
      );
    }

    await pumpStats(tester, size: const Size(360, 900));

    final sessionSize = tester.getSize(
      find.byKey(const ValueKey('stats-session-count')),
    );
    for (final key in [
      'stats-average-session',
      'stats-best-day',
      'stats-longest-streak',
    ]) {
      final size = tester.getSize(find.byKey(ValueKey(key)));
      expect(size.width, sessionSize.width, reason: '$key width');
      expect(size.height, sessionSize.height, reason: '$key height');
    }

    final recent = find.byKey(const ValueKey('stats-recent-sessions'));
    expect(
      find.descendant(of: recent, matching: find.byType(BookCover)),
      findsNWidgets(4),
    );
    for (final id in ['session-5', 'session-4', 'session-3', 'session-2']) {
      expect(find.byKey(ValueKey('stats-recent-session-$id')), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('stats-recent-session-session-1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('stats-recent-session-session-0')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('range selector switches 7, 30 and 90 day reports', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await seedBook(id: 'book', title: 'Book');
    await seedSession(
      id: 'today',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 3600,
    );
    await seedSession(
      id: 'twenty-days',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 11, 14, 9),
      durationSeconds: 1800,
    );
    await seedSession(
      id: 'sixty-days',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 10, 5, 9),
      durationSeconds: 900,
    );

    await pumpStats(tester);

    expect(find.byKey(const ValueKey('stats-range-7')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-range-30')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-range-90')), findsOneWidget);
    expect(find.bySemanticsLabel('Last 7 days'), findsWidgets);
    expect(find.bySemanticsLabel('Last 30 days'), findsWidgets);
    expect(find.bySemanticsLabel('Last 90 days'), findsWidgets);
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('stats-range-30')),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates,
      hasLength(30),
    );
    expect(cardText('stats-total-time', '1h 30m'), findsOneWidget);
    expect(cardText('stats-session-count', '2 sessions'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('stats-range-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stats-range-7')));
    await tester.pumpAndSettle();
    expect(find.text('Last 7 days'), findsWidgets);
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('stats-range-7')),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates.first,
      CalendarDay(2026, 11, 28),
    );
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates,
      hasLength(7),
    );
    expect(cardText('stats-total-time', '1h'), findsOneWidget);
    expect(cardText('stats-session-count', '1 session'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('stats-range-90')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stats-range-90')));
    await tester.pumpAndSettle();
    expect(find.text('Last 90 days'), findsWidgets);
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates,
      hasLength(90),
    );
    expect(cardText('stats-total-time', '1h 45m'), findsOneWidget);
    expect(cardText('stats-session-count', '3 sessions'), findsOneWidget);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty selected range with older history keeps the dashboard', (
    tester,
  ) async {
    await seedBook(id: 'book', title: 'Book');
    final oldDay = CalendarDay(2026, 12, 4).addDays(-100);
    await seedSession(
      id: 'old',
      bookId: 'book',
      startedAtLocal: oldDay.toLocalDateTime().add(const Duration(hours: 9)),
      durationSeconds: 3600,
    );

    await pumpStats(tester);

    expect(find.text('No reading time yet.'), findsNothing);
    expect(cardText('stats-total-time', '0m'), findsOneWidget);
    expect(cardText('stats-session-count', '0 sessions'), findsOneWidget);
    expect(cardText('stats-average-session', '0m'), findsOneWidget);
    expect(cardText('stats-best-day', 'None'), findsOneWidget);
    expect(cardText('stats-current-streak', '0 days'), findsOneWidget);
    expect(cardText('stats-longest-streak', '1 day'), findsOneWidget);
    expect(find.text('No reading time in this range.'), findsOneWidget);
    expect(find.text('No books recorded in this range.'), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-daily-section')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stats-per-book-section')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('stats-range-30')), findsOneWidget);
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates,
      hasLength(30),
    );
    expect(
      tester
          .widget<StatsBarChart>(find.byType(StatsBarChart))
          .values
          .every((value) => value == 0),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading state shows a centered spinner', (tester) async {
    final repository = PendingStatisticsRepository(database);
    addTearDown(repository.dispose);
    await pumpStats(tester, repository: repository, settle: false);

    expect(find.byKey(const ValueKey('stats-loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('No reading time yet.'), findsNothing);
  });

  testWidgets('error state shows message and retry refetches', (tester) async {
    await seedBook(id: 'book', title: 'Book');
    await seedSession(
      id: 'today',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 60,
    );
    final repository = FlakyStatisticsRepository(
      database,
      clock: () => fixedNow.toUtc(),
    );

    await pumpStats(tester, repository: repository);

    expect(find.byKey(const ValueKey('stats-error')), findsOneWidget);
    expect(find.text('Statistics could not be loaded.'), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-retry')), findsOneWidget);
    expect(repository.watchCalls, 1);

    await tester.tap(find.byKey(const ValueKey('stats-retry')));
    await tester.pumpAndSettle();

    expect(repository.watchCalls, 2);
    expect(find.byKey(const ValueKey('stats-error')), findsNothing);
    expect(find.byType(StatsBarChart), findsOneWidget);
    expect(cardText('stats-total-time', '1m'), findsOneWidget);
  });

  testWidgets('long titles, large values and compact widths do not overflow', (
    tester,
  ) async {
    await seedBook(
      id: 'book',
      title: 'A very long book title that must wrap or truncate cleanly ' * 6,
    );
    await seedSession(
      id: 'huge',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 359999,
    );

    await pumpStats(tester, size: const Size(360, 900));

    expect(find.textContaining('A very long book title'), findsWidgets);
    for (final days in [7, 30, 90]) {
      final size = tester.getSize(find.byKey(ValueKey('stats-range-$days')));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('layouts fit 360, 800 and 1400 logical pixels', (tester) async {
    await seedBook(id: 'book', title: 'Responsive Book');
    await seedSession(
      id: 'today',
      bookId: 'book',
      startedAtLocal: DateTime(2026, 12, 4, 9),
      durationSeconds: 3600,
    );

    await pumpStats(tester, size: const Size(360, 900));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('stats-range-7')), findsOneWidget);
    expect(find.byType(StatsBarChart), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stats-per-book-section')),
      findsOneWidget,
    );

    tester.view.physicalSize = const Size(800, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('stats-range-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stats-range-7')));
    await tester.pumpAndSettle();
    expect(find.text('Last 7 days'), findsWidgets);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('stats-range-90')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stats-range-90')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<StatsBarChart>(find.byType(StatsBarChart)).dates,
      hasLength(90),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('StatsBarChart exposes 90 days and fits a compact width', (
    tester,
  ) async {
    final start = CalendarDay(2026, 9, 6);
    final days = [
      for (var index = 0; index < 90; index++)
        DailyStat(
          day: start.addDays(index),
          durationSeconds: index == 89 ? 3600 : 0,
          sessionCount: index == 89 ? 1 : 0,
        ),
    ];
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 320, child: StatsBarChart(days: days)),
          ),
        ),
      ),
    );

    final chart = tester.widget<StatsBarChart>(find.byType(StatsBarChart));
    expect(chart.dates, hasLength(90));
    expect(chart.dates.first, CalendarDay(2026, 9, 6));
    expect(chart.dates.last, CalendarDay(2026, 12, 4));
    expect(chart.values.last, 3600);
    expect(chart.values.take(89).every((value) => value == 0), isTrue);
    expect(find.byKey(const ValueKey('stats-bar-2026-09-06')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-bar-2026-12-04')), findsOneWidget);
    expect(find.bySemanticsLabel('Sun, 6 Sep: no reading'), findsOneWidget);
    expect(find.bySemanticsLabel('Fri, 4 Dec: 1h'), findsOneWidget);
    expect(find.text('6 Sep'), findsOneWidget);
    expect(find.text('4 Dec'), findsOneWidget);
    final chartRect = tester.getRect(find.byType(StatsBarChart));
    for (final day in chart.dates) {
      final rect = tester.getRect(find.byKey(ValueKey('stats-bar-$day')));
      expect(rect.left, greaterThanOrEqualTo(chartRect.left));
      expect(rect.right, lessThanOrEqualTo(chartRect.right));
    }
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
}

class PendingStatisticsRepository extends StatisticsRepository {
  PendingStatisticsRepository(super.db);

  final StreamController<StatisticsSnapshot> _controller =
      StreamController<StatisticsSnapshot>();

  Future<void> dispose() => _controller.close();

  @override
  Stream<StatisticsSnapshot> watchStatistics({
    StatisticsRange range = StatisticsRange.thirty,
    DateTime? now,
  }) {
    return _controller.stream;
  }
}

class FlakyStatisticsRepository extends StatisticsRepository {
  FlakyStatisticsRepository(super.db, {super.clock});

  int watchCalls = 0;

  @override
  Stream<StatisticsSnapshot> watchStatistics({
    StatisticsRange range = StatisticsRange.thirty,
    DateTime? now,
  }) {
    watchCalls++;
    if (watchCalls == 1) {
      return Stream<StatisticsSnapshot>.error(StateError('read failed'));
    }
    return super.watchStatistics(range: range, now: now);
  }
}
