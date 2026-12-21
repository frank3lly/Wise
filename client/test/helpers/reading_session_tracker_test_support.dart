import 'package:wise/features/reading/application/reading_session_tracker.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
import 'package:wise/features/reading/domain/reading_session.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';

import 'fake_timers.dart';

/// In-memory session repository used by widget tests that do not inspect rows.
class FakeReadingSessionRepository implements ReadingSessionRepository {
  final List<({String bookId, DateTime startedAt, DateTime endedAt})>
  recordedSegments = [];

  @override
  Future<List<ReadingSession>> recordSegment({
    required String bookId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    final start = startedAt.toUtc();
    final end = endedAt.toUtc();
    recordedSegments.add((bookId: bookId, startedAt: start, endedAt: end));
    return const [];
  }

  @override
  Future<List<ReadingSession>> getSessions({String? bookId}) async => const [];

  @override
  Stream<List<ReadingSession>> watchSessions({String? bookId}) =>
      Stream.value(const []);
}

/// Builds an injectable tracker factory with fake timers and a UTC clock.
ReadingSessionTrackerFactory createTestSessionTrackerFactory({
  required DateTime Function() clock,
  ReadingSessionRepository? repository,
  FakeTimerScheduler? timerScheduler,
  void Function(ReadingSessionTracker tracker)? onCreated,
}) {
  final scheduler = timerScheduler ?? FakeTimerScheduler();
  final sessionRepository = repository ?? FakeReadingSessionRepository();
  return (bookId) {
    final tracker = ReadingSessionTracker(
      bookId: bookId,
      repository: sessionRepository,
      idleTimeout: ReadingSessionTracker.defaultIdleTimeout,
      timerScheduler: scheduler.schedule,
      clock: clock,
    );
    onCreated?.call(tracker);
    return tracker;
  };
}
