import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../library/domain/book_format.dart';

import '../data/reader_repository.dart';
import '../domain/reader_document_controller.dart';
import '../domain/reader_position.dart';
import '../domain/reader_position_commit_notifier.dart';
import '../domain/reading_locator.dart';

/// Schedules a debounced callback and returns a function that cancels it.
typedef ProgressTimerScheduler = void Function() Function(
  Duration delay,
  void Function() callback,
);

/// Coordinates loading, restoring and saving the reading position for one book.
class ReaderProgressController {
  ReaderProgressController({
    required this.bookId,
    required this.repository,
    required this.document,
    this.debounce = const Duration(milliseconds: 500),
    ProgressTimerScheduler? timerScheduler,
    DateTime Function()? clock,
    this.onSaveError,
  }) : _timerScheduler = timerScheduler ?? _defaultTimerScheduler,
       _clock = clock ?? (() => DateTime.now().toUtc());

  static void Function() _defaultTimerScheduler(
    Duration delay,
    void Function() callback,
  ) {
    final timer = Timer(delay, callback);
    return timer.cancel;
  }

  final String bookId;
  final ReaderRepository repository;
  final ReaderDocumentController document;
  final Duration debounce;
  final ProgressTimerScheduler _timerScheduler;
  final DateTime Function() _clock;
  final void Function(Object error)? onSaveError;

  ReadingLocator? _savedLocator;
  ReaderPosition? _lastPosition;
  DateTime? _lastPositionAt;
  StreamSubscription<ReaderPosition>? _positionSubscription;
  StreamSubscription<void>? _commitSubscription;
  void Function()? _cancelTimer;
  bool _started = false;
  bool _restoring = false;
  bool _dirty = false;
  bool _disposed = false;
  Object? _lastSaveError;
  Future<void>? _inFlightSave;

  /// The last save failure, cleared by the next successful save.
  Object? get lastSaveError => _lastSaveError;

  /// Whether the saved position is still being restored.
  bool get isRestoring => _restoring;

  /// When the last position event was received.
  DateTime? get lastPositionAt => _lastPositionAt;

  /// Loads saved progress before the viewer starts.
  ///
  /// Invalid or wrong-format locators are ignored and the reader starts at
  /// the beginning (page 1 for PDF).
  Future<void> load() async {
    try {
      final progress = await repository.getProgress(bookId);
      final locator = progress?.locator;
      _savedLocator = _locatorMatchesDocument(locator) ? locator : null;
    } on FormatException {
      _savedLocator = null;
    } on ArgumentError {
      _savedLocator = null;
    }
  }

  bool _locatorMatchesDocument(ReadingLocator? locator) {
    return switch ((document.format, locator)) {
      (BookFormat.pdf, PdfLocator()) => true,
      (BookFormat.epub, EpubLocator()) => true,
      _ => false,
    };
  }

  /// The initial page passed to the viewer, clamped when the page count is known.
  int get initialPage {
    final saved = _savedLocator;
    if (saved is! PdfLocator) return 1;
    final count = document.pageCount;
    if (count != null && count > 0) {
      return saved.page.clamp(1, count);
    }
    return saved.page;
  }

  /// Starts listening for positions and restores the saved locator, if any.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _positionSubscription = document.positionStream.listen(_onPosition);
    final source = document;
    if (source is ReaderPositionCommitNotifier) {
      final notifier = source as ReaderPositionCommitNotifier;
      _commitSubscription = notifier.positionCommitStream.listen((_) {
        if (!_restoring && !_disposed) {
          unawaited(flush());
        }
      });
    }

    final saved = _savedLocator;
    if (saved != null) {
      _restoring = true;
    }
    final current = document.position;
    if (current != null) {
      _onPosition(current);
    }
    if (saved != null) {
      unawaited(_restore(saved));
    }
  }

  ReadingLocator _clampLocator(ReadingLocator locator) {
    if (locator is! PdfLocator) return locator;
    final count = document.pageCount;
    if (count == null || count <= 0) return locator;
    final page = locator.page.clamp(1, count);
    if (page == locator.page) return locator;
    return locator.copyWith(page: page);
  }

  Future<void> _restore(ReadingLocator saved) async {
    try {
      await document.restore(_clampLocator(saved));
    } catch (_) {
      // The reader remains usable at its default position.
    } finally {
      _restoring = false;
    }
  }

  ReaderPosition _clampPosition(ReaderPosition position) {
    final percent = position.percent.isFinite
        ? position.percent.clamp(0.0, 1.0)
        : 0.0;
    final locator = position.locator;
    if (locator is PdfLocator) {
      final count = document.pageCount;
      if (count != null && count > 0) {
        final page = locator.page.clamp(1, count);
        final clampedPercent = (page / count).clamp(0.0, 1.0);
        if (page != locator.page || percent != clampedPercent) {
          return ReaderPosition(
            locator: locator.copyWith(page: page),
            percent: clampedPercent,
          );
        }
      }
    }
    if (percent != position.percent) {
      return ReaderPosition(locator: locator, percent: percent);
    }
    return position;
  }

  void _onPosition(ReaderPosition position) {
    if (_disposed) return;
    _lastPosition = _clampPosition(position);
    _lastPositionAt = _clock();
    if (_restoring) return;
    _dirty = true;
    _scheduleDebouncedSave();
  }

  void _scheduleDebouncedSave() {
    _cancelTimer?.call();
    _cancelTimer = _timerScheduler(debounce, () {
      _cancelTimer = null;
      if (_disposed) return;
      unawaited(_saveLatest());
    });
  }

  Future<void> _saveLatest() {
    final position = _lastPosition;
    if (position == null || _restoring) return Future.value();
    _dirty = false;
    final previous = _inFlightSave;
    late final Future<void> current;
    current = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // The previous save already reported its own failure.
        }
      }
      try {
        await repository.saveProgress(
          bookId: bookId,
          locator: position.locator,
          percent: position.percent,
        );
        _lastSaveError = null;
      } catch (error) {
        _dirty = true;
        _lastSaveError = error;
        onSaveError?.call(error);
      }
    }();
    _inFlightSave = current;
    return current.whenComplete(() {
      if (identical(_inFlightSave, current)) {
        _inFlightSave = null;
      }
    });
  }

  /// Saves the latest known position immediately and cancels the debounce timer.
  Future<void> flush() async {
    _cancelTimer?.call();
    _cancelTimer = null;
    if (_disposed) return;
    if (!_restoring && _lastPosition != null && _dirty) {
      await _saveLatest();
    }
    final pending = _inFlightSave;
    if (pending != null) {
      await pending;
    }
  }

  /// Flushes pending progress when the app leaves the foreground.
  void handleAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(flush());
    }
  }

  /// Cancels timers and subscriptions and flushes pending progress.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cancelTimer?.call();
    _cancelTimer = null;
    final positionSubscription = _positionSubscription;
    final commitSubscription = _commitSubscription;
    _positionSubscription = null;
    _commitSubscription = null;
    final save = (_dirty && !_restoring && _lastPosition != null)
        ? _saveLatest()
        : null;
    await positionSubscription?.cancel();
    await commitSubscription?.cancel();
    if (save != null) {
      await save;
    }
    final pending = _inFlightSave;
    if (pending != null) {
      await pending;
    }
  }
}
