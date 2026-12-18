import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/application/reading_session_tracker.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
import 'package:wise/features/reading/domain/reading_session.dart';

import '../../../helpers/fake_timers.dart';
import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late RecordingReadingSessionRepository repository;
  late FakeTimerScheduler scheduler;

  setUp(() async {
    database = openTestDatabase();
    clock = TestClock();
    final books = BookRepository(database, clock: clock.call);
    await books.insertImportedBook(
      id: 'book',
      title: 'Book',
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 100,
      filePath: 'books/book.pdf',
    );
    repository = RecordingReadingSessionRepository(database, clock: clock.call);
    scheduler = FakeTimerScheduler();
  });

  tearDown(() => database.close());

  ReadingSessionTracker makeTracker({
    Duration idleTimeout = ReadingSessionTracker.defaultIdleTimeout,
    void Function(Object error)? onSaveError,
  }) {
    return ReadingSessionTracker(
      bookId: 'book',
      repository: repository,
      idleTimeout: idleTimeout,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
      onSaveError: onSaveError,
    );
  }

  Future<void> flush() => pumpEventQueue();

  test(
    'start and stop write one segment and dispose writes nothing extra',
    () async {
      final tracker = makeTracker();
      final start = clock.current;

      tracker.start();
      expect(tracker.isStarted, isTrue);
      expect(tracker.isActive, isTrue);
      expect(tracker.isIdle, isFalse);
      expect(tracker.isBackgrounded, isFalse);
      expect(scheduler.activeCount, 1);
      expect(scheduler.latestActive.delay, const Duration(minutes: 2));

      clock.advance(const Duration(seconds: 30));
      await tracker.stop();
      expect(tracker.isActive, isFalse);
      expect(tracker.isStarted, isFalse);
      expect(tracker.isStopped, isTrue);
      expect(scheduler.activeCount, 0);

      await tracker.dispose();
      await tracker.dispose();
      await tracker.stop();
      await flush();

      expect(tracker.isDisposed, isTrue);
      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.startedAt, start);
      expect(
        repository.calls.single.endedAt,
        start.add(const Duration(seconds: 30)),
      );
      final rows = await repository.getSessions(bookId: 'book');
      expect(rows, hasLength(1));
      expect(rows.single.durationSeconds, 30);
      expect(rows.single.startedAt, start);
      expect(rows.single.endedAt, start.add(const Duration(seconds: 30)));
      expect(tracker.pendingSaveCount, 0);
      expect(tracker.lastSaveError, isNull);
      expect(scheduler.activeCount, 0);
    },
  );

  test(
    'activity restarts the idle timer without splitting the segment',
    () async {
      final tracker = makeTracker();
      final start = clock.current;
      tracker.start();
      final firstTimer = scheduler.latestActive;

      clock.advance(const Duration(seconds: 30));
      tracker.recordActivity();
      expect(firstTimer.active, isFalse);
      expect(scheduler.activeCount, 1);
      expect(scheduler.latestActive.delay, const Duration(minutes: 2));

      clock.advance(const Duration(seconds: 40));
      tracker.recordActivity();
      expect(scheduler.timers, hasLength(3));
      expect(scheduler.activeCount, 1);

      clock.advance(const Duration(seconds: 20));
      await tracker.stop();
      await flush();

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.startedAt, start);
      expect(
        repository.calls.single.endedAt,
        start.add(const Duration(seconds: 90)),
      );
      final rows = await repository.getSessions();
      expect(rows.single.durationSeconds, 90);
      expect(scheduler.activeCount, 0);
    },
  );

  test(
    'idle timeout stops counting and later activity starts a new segment',
    () async {
      final tracker = makeTracker();
      final start = clock.current;
      tracker.start();

      clock.advance(const Duration(minutes: 2));
      scheduler.fireLatest();
      await flush();

      expect(tracker.isStarted, isTrue);
      expect(tracker.isActive, isFalse);
      expect(tracker.isIdle, isTrue);
      expect(scheduler.activeCount, 0);
      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.startedAt, start);
      expect(
        repository.calls.single.endedAt,
        start.add(const Duration(minutes: 2)),
      );

      clock.advance(const Duration(minutes: 30));
      expect(repository.calls, hasLength(1));
      expect((await repository.getSessions()).single.durationSeconds, 120);

      tracker.recordActivity();
      expect(tracker.isIdle, isFalse);
      expect(tracker.isActive, isTrue);
      expect(scheduler.activeCount, 1);
      final secondStart = clock.current;

      clock.advance(const Duration(seconds: 10));
      await tracker.stop();
      await flush();

      final rows = await repository.getSessions();
      expect(rows.map((row) => row.durationSeconds), [120, 10]);
      expect(rows.first.startedAt, start);
      expect(rows.first.endedAt, start.add(const Duration(minutes: 2)));
      expect(rows.last.startedAt, secondStart);
      expect(rows.last.endedAt, secondStart.add(const Duration(seconds: 10)));
      expect(scheduler.activeCount, 0);
    },
  );

  test(
    'lifecycle background states finalize immediately and resume continues',
    () async {
      final tracker = makeTracker();
      final start = clock.current;
      tracker.start();

      clock.advance(const Duration(seconds: 10));
      tracker.handleAppLifecycleState(AppLifecycleState.inactive);
      await flush();
      expect(tracker.isBackgrounded, isTrue);
      expect(tracker.isActive, isFalse);
      expect(scheduler.activeCount, 0);
      expect(repository.calls, hasLength(1));

      tracker.handleAppLifecycleState(AppLifecycleState.hidden);
      tracker.handleAppLifecycleState(AppLifecycleState.paused);
      tracker.handleAppLifecycleState(AppLifecycleState.detached);
      await flush();
      expect(tracker.isBackgrounded, isTrue);
      expect(repository.calls, hasLength(1));

      clock.advance(const Duration(seconds: 5));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      expect(tracker.isBackgrounded, isFalse);
      expect(tracker.isActive, isTrue);
      expect(scheduler.activeCount, 1);
      final secondStart = clock.current;

      clock.advance(const Duration(seconds: 10));
      tracker.handleAppLifecycleState(AppLifecycleState.hidden);
      await flush();
      expect(tracker.isBackgrounded, isTrue);
      expect(scheduler.activeCount, 0);

      clock.advance(const Duration(seconds: 5));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      final thirdStart = clock.current;

      clock.advance(const Duration(seconds: 10));
      tracker.handleAppLifecycleState(AppLifecycleState.paused);
      await flush();

      clock.advance(const Duration(seconds: 5));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      final fourthStart = clock.current;

      clock.advance(const Duration(seconds: 10));
      tracker.handleAppLifecycleState(AppLifecycleState.detached);
      await flush();

      clock.advance(const Duration(seconds: 5));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      final fifthStart = clock.current;
      clock.advance(const Duration(seconds: 5));
      await tracker.stop();
      await flush();

      final rows = await repository.getSessions();
      expect(rows, hasLength(5));
      expect(rows[0].startedAt, start);
      expect(rows[0].endedAt, start.add(const Duration(seconds: 10)));
      expect(rows[1].startedAt, secondStart);
      expect(rows[1].endedAt, secondStart.add(const Duration(seconds: 10)));
      expect(rows[2].startedAt, thirdStart);
      expect(rows[2].endedAt, thirdStart.add(const Duration(seconds: 10)));
      expect(rows[3].startedAt, fourthStart);
      expect(rows[3].endedAt, fourthStart.add(const Duration(seconds: 10)));
      expect(rows[4].startedAt, fifthStart);
      expect(rows[4].endedAt, fifthStart.add(const Duration(seconds: 5)));
      expect(rows.map((row) => row.durationSeconds), [10, 10, 10, 10, 5]);
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i].startedAt.isAfter(rows[i - 1].endedAt), isTrue);
      }
      expect(scheduler.activeCount, 0);
    },
  );

  test(
    'idle pause survives background and resume until activity arrives',
    () async {
      final tracker = makeTracker();
      tracker.start();
      clock.advance(const Duration(minutes: 2));
      scheduler.fireLatest();
      await flush();
      expect(tracker.isIdle, isTrue);
      expect((await repository.getSessions()).single.durationSeconds, 120);

      tracker.handleAppLifecycleState(AppLifecycleState.paused);
      expect(tracker.isBackgrounded, isTrue);
      expect(tracker.isIdle, isTrue);
      expect(tracker.isActive, isFalse);
      expect(scheduler.activeCount, 0);

      clock.advance(const Duration(hours: 1));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      expect(tracker.isBackgrounded, isFalse);
      expect(tracker.isIdle, isTrue);
      expect(tracker.isActive, isFalse);
      expect(scheduler.activeCount, 0);
      expect(repository.calls, hasLength(1));

      clock.advance(const Duration(minutes: 10));
      expect(tracker.isActive, isFalse);
      expect(repository.calls, hasLength(1));

      tracker.recordActivity();
      expect(tracker.isIdle, isFalse);
      expect(tracker.isActive, isTrue);
      expect(scheduler.activeCount, 1);
      final resumedAt = clock.current;
      clock.advance(const Duration(seconds: 15));
      await tracker.stop();
      await flush();

      final rows = await repository.getSessions();
      expect(rows.map((row) => row.durationSeconds), [120, 15]);
      expect(rows.last.startedAt, resumedAt);
      expect(scheduler.activeCount, 0);
    },
  );

  test('stop and dispose are idempotent across active, idle and backgrounded states', () async {
    final activeTracker = makeTracker();
    activeTracker.start();
    final start = clock.current;
    clock.advance(const Duration(seconds: 10));
    await Future.wait([activeTracker.stop(), activeTracker.stop()]);
    await activeTracker.dispose();
    await activeTracker.dispose();
    expect(repository.calls, hasLength(1));
    expect((await repository.getSessions()).single.startedAt, start);

    final calls = repository.calls.length;
    activeTracker.recordActivity();
    activeTracker.handleAppLifecycleState(AppLifecycleState.paused);
    activeTracker.handleAppLifecycleState(AppLifecycleState.resumed);
    activeTracker.start();
    await flush();
    expect(trackerIsUntouched(activeTracker), isTrue);
    expect(repository.calls, hasLength(calls));
    expect(scheduler.activeCount, 0);

    final idleTracker = makeTracker();
    clock.advance(const Duration(seconds: 1));
    idleTracker.start();
    clock.advance(const Duration(minutes: 2));
    scheduler.fireLatest();
    await flush();
    final rowsAfterIdle = (await repository.getSessions()).length;
    await idleTracker.stop();
    await idleTracker.dispose();
    await flush();
    expect((await repository.getSessions()).length, rowsAfterIdle);
    expect(scheduler.activeCount, 0);

    final backgroundTracker = makeTracker();
    clock.advance(const Duration(seconds: 1));
    backgroundTracker.start();
    clock.advance(const Duration(seconds: 10));
    backgroundTracker.handleAppLifecycleState(AppLifecycleState.paused);
    await flush();
    final callsAfterPause = repository.calls.length;
    await backgroundTracker.stop();
    await backgroundTracker.dispose();
    await flush();
    expect(repository.calls, hasLength(callsAfterPause));
    backgroundTracker.recordActivity();
    backgroundTracker.handleAppLifecycleState(AppLifecycleState.resumed);
    await flush();
    expect(repository.calls, hasLength(callsAfterPause));
    expect(scheduler.activeCount, 0);

    final disposedTracker = makeTracker();
    clock.advance(const Duration(seconds: 1));
    disposedTracker.start();
    clock.advance(const Duration(seconds: 10));
    await disposedTracker.dispose();
    await disposedTracker.stop();
    await disposedTracker.dispose();
    await flush();
    expect(disposedTracker.isStopped, isTrue);
    expect(disposedTracker.isDisposed, isTrue);
    expect(disposedTracker.isActive, isFalse);
    expect(scheduler.activeCount, 0);
  });

  test(
    'clock moving backwards drops the segment and short segments pass through',
    () async {
      final tracker = makeTracker();
      final start = clock.current;
      tracker.start();
      clock.current = start.subtract(const Duration(seconds: 5));
      await tracker.stop();
      await flush();

      expect(repository.calls, isEmpty);
      expect(tracker.lastSaveError, isNull);
      expect(await repository.getSessions(), isEmpty);
      expect(scheduler.activeCount, 0);

      final shortTracker = makeTracker();
      final shortStart = clock.current;
      shortTracker.start();
      clock.advance(const Duration(milliseconds: 500));
      await shortTracker.stop();
      await flush();

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.startedAt, shortStart);
      expect(
        repository.calls.single.endedAt,
        shortStart.add(const Duration(milliseconds: 500)),
      );
      expect(await repository.getSessions(), isEmpty);
      expect(shortTracker.lastSaveError, isNull);
      expect(shortTracker.pendingSaveCount, 0);
    },
  );

  test(
    'failed save reports once, stays pending and retries on resume',
    () async {
      final errors = <Object>[];
      repository.failuresRemaining = 1;
      final tracker = makeTracker(onSaveError: errors.add);
      final start = clock.current;
      tracker.start();
      clock.advance(const Duration(seconds: 10));
      tracker.handleAppLifecycleState(AppLifecycleState.paused);
      await flush();

      expect(repository.calls, hasLength(1));
      expect(errors, hasLength(1));
      expect(tracker.lastSaveError, isNotNull);
      expect(tracker.pendingSaveCount, 1);
      expect(await repository.getSessions(), isEmpty);

      clock.advance(const Duration(seconds: 5));
      tracker.handleAppLifecycleState(AppLifecycleState.resumed);
      await flush();

      expect(repository.calls, hasLength(2));
      expect(errors, hasLength(1));
      expect(tracker.lastSaveError, isNull);
      expect(tracker.pendingSaveCount, 0);
      final firstRows = await repository.getSessions();
      expect(firstRows, hasLength(1));
      expect(firstRows.single.startedAt, start);
      expect(firstRows.single.endedAt, start.add(const Duration(seconds: 10)));
      expect(firstRows.single.durationSeconds, 10);

      clock.advance(const Duration(seconds: 5));
      await tracker.stop();
      await flush();

      expect(repository.calls, hasLength(3));
      final rows = await repository.getSessions();
      expect(rows.map((row) => row.durationSeconds), [10, 5]);
      expect(tracker.pendingSaveCount, 0);
    },
  );

  test('failed save retries on stop without duplicating rows', () async {
    final errors = <Object>[];
    repository.failuresRemaining = 1;
    final tracker = makeTracker(onSaveError: errors.add);
    final start = clock.current;
    tracker.start();
    clock.advance(const Duration(seconds: 10));
    tracker.handleAppLifecycleState(AppLifecycleState.paused);
    await flush();

    expect(repository.calls, hasLength(1));
    expect(errors, hasLength(1));
    expect(tracker.pendingSaveCount, 1);
    expect(await repository.getSessions(), isEmpty);

    clock.advance(const Duration(seconds: 5));
    await tracker.stop();
    await flush();

    expect(repository.calls, hasLength(2));
    expect(errors, hasLength(1));
    expect(tracker.pendingSaveCount, 0);
    expect(tracker.lastSaveError, isNull);
    final rows = await repository.getSessions();
    expect(rows, hasLength(1));
    expect(rows.single.startedAt, start);
    expect(rows.single.durationSeconds, 10);

    await tracker.dispose();
    await flush();
    expect(repository.calls, hasLength(2));
    expect(await repository.getSessions(), hasLength(1));
  });

  test('multiple pending segments save in order without duplicates', () async {
    final errors = <Object>[];
    repository.failSaves = true;
    final tracker = makeTracker(onSaveError: errors.add);
    final start = clock.current;

    tracker.start();
    clock.advance(const Duration(seconds: 10));
    tracker.handleAppLifecycleState(AppLifecycleState.paused);
    await flush();
    expect(repository.calls, hasLength(1));
    expect(tracker.pendingSaveCount, 1);

    clock.advance(const Duration(seconds: 5));
    tracker.handleAppLifecycleState(AppLifecycleState.resumed);
    await flush();
    expect(repository.calls, hasLength(2));
    expect(tracker.pendingSaveCount, 1);
    final secondStart = clock.current;

    clock.advance(const Duration(seconds: 10));
    await tracker.stop();
    await flush();
    expect(repository.calls, hasLength(3));
    expect(tracker.pendingSaveCount, 2);
    expect(errors, hasLength(3));
    expect(await repository.getSessions(), isEmpty);

    repository.failSaves = false;
    await tracker.dispose();
    await flush();
    expect(repository.calls, hasLength(5));
    expect(errors, hasLength(3));
    expect(tracker.pendingSaveCount, 0);
    expect(tracker.lastSaveError, isNull);
    expect(repository.successfulCalls, [
      RecordedSegment(start, start.add(const Duration(seconds: 10))),
      RecordedSegment(
        secondStart,
        secondStart.add(const Duration(seconds: 10)),
      ),
    ]);

    final rows = await repository.getSessions();
    expect(rows, hasLength(2));
    expect(rows[0].startedAt, start);
    expect(rows[0].endedAt, start.add(const Duration(seconds: 10)));
    expect(rows[0].durationSeconds, 10);
    expect(rows[1].startedAt, secondStart);
    expect(rows[1].endedAt, secondStart.add(const Duration(seconds: 10)));
    expect(rows[1].durationSeconds, 10);

    await tracker.dispose();
    await tracker.stop();
    await flush();
    expect(repository.calls, hasLength(5));
    expect(await repository.getSessions(), hasLength(2));
  });
}

bool trackerIsUntouched(ReadingSessionTracker tracker) {
  return !tracker.isStarted &&
      !tracker.isActive &&
      !tracker.isIdle &&
      !tracker.isBackgrounded &&
      tracker.isStopped &&
      tracker.isDisposed;
}

class RecordedSegment {
  const RecordedSegment(this.startedAt, this.endedAt);

  final DateTime startedAt;
  final DateTime endedAt;

  @override
  bool operator ==(Object other) {
    return other is RecordedSegment &&
        other.startedAt == startedAt &&
        other.endedAt == endedAt;
  }

  @override
  int get hashCode => Object.hash(startedAt, endedAt);

  @override
  String toString() => 'RecordedSegment($startedAt, $endedAt)';
}

class RecordingReadingSessionRepository extends ReadingSessionRepository {
  RecordingReadingSessionRepository(super.db, {super.clock});

  final List<RecordedSegment> calls = [];
  final List<RecordedSegment> successfulCalls = [];
  int failuresRemaining = 0;
  bool failSaves = false;
  Completer<void>? gate;

  @override
  Future<List<ReadingSession>> recordSegment({
    required String bookId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    calls.add(RecordedSegment(startedAt, endedAt));
    final pendingGate = gate;
    if (pendingGate != null) await pendingGate.future;
    if (failSaves || failuresRemaining > 0) {
      if (failuresRemaining > 0) failuresRemaining--;
      throw StateError('save failed');
    }
    final result = await super.recordSegment(
      bookId: bookId,
      startedAt: startedAt,
      endedAt: endedAt,
    );
    successfulCalls.add(RecordedSegment(startedAt, endedAt));
    return result;
  }
}
