import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/reading_session_repository.dart';

/// Schedules an idle timer and returns a function that cancels it.
typedef ReadingSessionTimerScheduler = void Function() Function(
  Duration delay,
  void Function() callback,
);

class _FinalizedSegment {
  const _FinalizedSegment({required this.startedAt, required this.endedAt});

  final DateTime startedAt;
  final DateTime endedAt;
}

/// Measures active reading time for one open book.
///
/// An active segment starts with tracking, on resume while reading remains
/// active, or on activity after an idle pause. Idle timeout, app backgrounding
/// and stop/dispose finalize the segment once and queue it for saving.
class ReadingSessionTracker {
  ReadingSessionTracker({
    required this.bookId,
    required this.repository,
    this.idleTimeout = defaultIdleTimeout,
    ReadingSessionTimerScheduler? timerScheduler,
    DateTime Function()? clock,
    this.onSaveError,
  }) : _timerScheduler = timerScheduler ?? _defaultTimerScheduler,
       _clock = clock ?? (() => DateTime.now().toUtc());

  /// The default idle timeout for an active reading segment.
  static const Duration defaultIdleTimeout = Duration(minutes: 2);

  static void Function() _defaultTimerScheduler(
    Duration delay,
    void Function() callback,
  ) {
    final timer = Timer(delay, callback);
    return timer.cancel;
  }

  final String bookId;
  final ReadingSessionRepository repository;
  final Duration idleTimeout;
  final ReadingSessionTimerScheduler _timerScheduler;
  final DateTime Function() _clock;
  final void Function(Object error)? onSaveError;

  bool _started = false;
  bool _stopped = false;
  bool _disposed = false;
  bool _idle = false;
  bool _backgrounded = false;
  DateTime? _activeStartedAt;
  void Function()? _cancelIdleTimer;
  final List<_FinalizedSegment> _pending = [];
  bool _pumping = false;
  Completer<void>? _pumpCompleter;
  Future<void>? _stopFuture;
  Future<void>? _disposeFuture;
  Object? _lastSaveError;

  /// Whether tracking has been started and is not stopped or disposed.
  bool get isStarted => _started && !_stopped && !_disposed;

  /// Whether an active reading segment is currently being measured.
  bool get isActive => _activeStartedAt != null && !_stopped && !_disposed;

  /// Whether tracking paused because the idle timeout expired.
  bool get isIdle => _idle;

  /// Whether the app left the foreground while tracking was started.
  bool get isBackgrounded => _backgrounded;

  /// Whether stop has been called.
  bool get isStopped => _stopped;

  /// Whether dispose has been called.
  bool get isDisposed => _disposed;

  /// The last repository save failure, cleared by the next successful save.
  Object? get lastSaveError => _lastSaveError;

  /// Number of finalized segments still waiting to be saved.
  int get pendingSaveCount => _pending.length;

  DateTime _now() => _clock().toUtc();

  /// Starts measuring from the current time when the reader is usable.
  void start() {
    if (_started || _stopped || _disposed) return;
    _started = true;
    if (_backgrounded) return;
    _beginActiveSegment();
  }

  /// Reports reader activity.
  ///
  /// While active this restarts the idle timer. After an idle pause it starts
  /// a new segment at the current time. Backgrounded or stopped tracking
  /// ignores activity.
  void recordActivity() {
    if (!_started || _stopped || _disposed || _backgrounded) return;
    if (_idle || _activeStartedAt == null) {
      _beginActiveSegment();
      return;
    }
    _scheduleIdleTimer();
  }

  /// Pauses or resumes tracking as the application moves between states.
  void handleAppLifecycleState(AppLifecycleState state) {
    if (_stopped || _disposed) return;
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (_backgrounded) return;
        _backgrounded = true;
        _cancelIdleTimer?.call();
        _cancelIdleTimer = null;
        _finalizeActiveSegment();
        unawaited(_flushPending());
      case AppLifecycleState.resumed:
        _backgrounded = false;
        if (!_started || _idle || _activeStartedAt != null) return;
        _beginActiveSegment();
    }
  }

  void _beginActiveSegment() {
    _idle = false;
    _activeStartedAt = _now();
    _scheduleIdleTimer();
    unawaited(_flushPending());
  }

  void _scheduleIdleTimer() {
    _cancelIdleTimer?.call();
    _cancelIdleTimer = _timerScheduler(idleTimeout, _handleIdleTimeout);
  }

  void _handleIdleTimeout() {
    _cancelIdleTimer = null;
    if (_stopped || _disposed || _backgrounded || _activeStartedAt == null) {
      return;
    }
    _idle = true;
    _finalizeActiveSegment();
    unawaited(_flushPending());
  }

  void _finalizeActiveSegment() {
    final startedAt = _activeStartedAt;
    _activeStartedAt = null;
    _cancelIdleTimer?.call();
    _cancelIdleTimer = null;
    if (startedAt == null) return;
    final endedAt = _now();
    if (!endedAt.isAfter(startedAt)) return;
    _pending.add(_FinalizedSegment(startedAt: startedAt, endedAt: endedAt));
  }

  /// Retries pending saves serially in finalization order.
  Future<void> _flushPending() {
    if (_pending.isEmpty) return Future.value();
    final existing = _pumpCompleter;
    if (_pumping && existing != null) return existing.future;
    _pumping = true;
    final completer = Completer<void>();
    _pumpCompleter = completer;
    () async {
      try {
        while (_pending.isNotEmpty) {
          final segment = _pending.first;
          try {
            await repository.recordSegment(
              bookId: bookId,
              startedAt: segment.startedAt,
              endedAt: segment.endedAt,
            );
          } catch (error) {
            _lastSaveError = error;
            try {
              onSaveError?.call(error);
            } catch (_) {
              // Reporting a failure must never escape into the reader.
            }
            break;
          }
          _lastSaveError = null;
          if (_pending.isNotEmpty && identical(_pending.first, segment)) {
            _pending.removeAt(0);
          }
        }
      } finally {
        _pumping = false;
        _pumpCompleter = null;
        if (!completer.isCompleted) completer.complete();
      }
    }();
    return completer.future;
  }

  /// Finalizes the active segment, cancels timers and awaits pending saves.
  Future<void> stop() {
    if (_stopFuture != null) return _stopFuture!;
    if (_disposed) return Future.value();
    _stopped = true;
    _cancelIdleTimer?.call();
    _cancelIdleTimer = null;
    _finalizeActiveSegment();
    final future = _flushPending();
    _stopFuture = future;
    return future;
  }

  /// Finalizes the active segment, cancels timers and awaits pending saves.
  Future<void> dispose() {
    if (_disposeFuture != null) return _disposeFuture!;
    if (_disposed) return Future.value();
    _disposed = true;
    _stopped = true;
    _cancelIdleTimer?.call();
    _cancelIdleTimer = null;
    _finalizeActiveSegment();
    final future = _flushPending();
    _disposeFuture = future;
    return future;
  }
}
