import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../library/domain/book_format.dart';
import '../domain/reader_document_controller.dart';
import '../domain/reader_outline_entry.dart';
import '../domain/reader_position.dart';
import '../domain/reader_position_commit_notifier.dart';
import '../domain/reader_search_session.dart';
import '../domain/reader_selection.dart';
import '../domain/reading_locator.dart';
import 'epub_engine_bridge.dart';
import 'webview_epub_engine_bridge.dart';

/// EPUB-specific controls layered on the shared document interface.
abstract interface class EpubReaderControls {
  bool get isReady;

  bool get canGoNext;

  bool get canGoPrevious;

  /// The current chapter label from the TOC when available.
  String? get currentChapterLabel;

  Future<void> nextPage();

  Future<void> previousPage();

  Future<void> goToFraction(double fraction);

  Future<void> applyStyle(EpubReaderStyle style);
}

/// [ReaderDocumentController] backed by the loopback EPUB WebView bridge.
class EpubDocumentController extends ChangeNotifier
    implements
        ReaderDocumentController,
        EpubReaderControls,
        ReaderPositionCommitNotifier {
  EpubDocumentController({
    required this.filePath,
    EpubEngineBridge? bridge,
    this.bookUrl,
  }) : _bridge = bridge ?? WebViewEpubEngineBridge(filePath: filePath) {
    _eventsSubscription = _bridge.events.listen(_handleEvent, onError: (_) {});
    unawaited(_openEngine());
  }

  final String filePath;
  final EpubEngineBridge _bridge;
  final String? bookUrl;

  StreamSubscription<EpubEngineEvent>? _eventsSubscription;
  final StreamController<ReaderPosition> _positionController =
      StreamController<ReaderPosition>.broadcast();
  final StreamController<ReaderSelection?> _selectionController =
      StreamController<ReaderSelection?>.broadcast();
  final StreamController<void> _commitController =
      StreamController<void>.broadcast();

  ReaderPosition? _position;
  ReaderSelection? _selection;
  List<ReaderOutlineEntry> _outline = const [];
  EpubLocator? _pendingRestore;
  EpubReaderStyle? _style;
  Completer<void>? _pendingRestoreCompleter;
  ReaderSearchSession? _activeSearchSession;
  double? _fraction;
  String? _currentChapterLabel;
  Object? _lastError;
  bool _isReady = false;
  bool _disposed = false;

  EpubEngineBridge get bridge => _bridge;

  Object? get lastError => _lastError;

  @override
  BookFormat get format => BookFormat.epub;

  @override
  int? get pageCount => null;

  @override
  bool get isReady => !_disposed && _isReady;

  @override
  ReaderPosition? get position => _position;

  @override
  Stream<ReaderPosition> get positionStream => _positionController.stream;

  @override
  Stream<void> get positionCommitStream => _commitController.stream;

  @override
  ReaderSelection? get selection => _selection;

  @override
  Stream<ReaderSelection?> get selectionStream => _selectionController.stream;

  @override
  bool get canGoNext => isReady && _fraction != null && _fraction! < 1.0 - 1e-9;

  @override
  bool get canGoPrevious => isReady && _fraction != null && _fraction! > 1e-9;

  @override
  String? get currentChapterLabel => _currentChapterLabel;

  Future<void> _openEngine() async {
    try {
      String? url = bookUrl;
      final bridge = _bridge;
      if (bridge is EpubBookUrlProvider) {
        final prepared = await (bridge as EpubBookUrlProvider).prepareBookUrl();
        url ??= prepared.toString();
      }
      if (_disposed || url == null || url.isEmpty) return;
      await bridge.openBook(url);
    } catch (_) {
      // The surface reports host failures; the controller must not throw.
    }
  }

  void _handleEvent(EpubEngineEvent event) {
    if (_disposed) return;
    switch (event) {
      case EpubEngineReady():
        _outline = [for (final entry in event.toc) _mapTocEntry(entry)];
        _isReady = true;
        _lastError = null;
        _notify();
        _flushPendingRestore();
      case EpubEngineRelocated():
        _handleRelocated(event);
      case EpubEngineError():
        _lastError = event.message;
        _completePendingRestore();
        _notify();
      case EpubEngineClosed():
        _isReady = false;
        _notify();
    }
  }

  void _handleRelocated(EpubEngineRelocated event) {
    try {
      final locator = EpubLocator(
        cfi: event.cfi,
        chapterIndex: event.sectionIndex,
        scrollOffset: 0,
      );
      final percent = event.fraction.isFinite
          ? event.fraction.clamp(0.0, 1.0)
          : 0.0;
      _fraction = percent;
      _currentChapterLabel = event.tocLabel;
      _position = ReaderPosition(locator: locator, percent: percent);
      if (!_positionController.isClosed) {
        _positionController.add(_position!);
      }
      _emitCommit();
      _notify();
    } catch (_) {
      // Invalid relocated CFIs are ignored without crashing the reader.
    }
  }

  ReaderOutlineEntry _mapTocEntry(EpubTocEntry entry) {
    final href = entry.href;
    return ReaderOutlineEntry(
      title: entry.label,
      destination: href,
      children: [for (final child in entry.children) _mapTocEntry(child)],
    );
  }

  void _flushPendingRestore() {
    final pending = _pendingRestore;
    final completer = _pendingRestoreCompleter;
    _pendingRestore = null;
    _pendingRestoreCompleter = null;
    if (pending == null) {
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
      return;
    }
    unawaited(
      _restoreNow(pending).whenComplete(() {
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
      }),
    );
  }

  void _completePendingRestore() {
    final completer = _pendingRestoreCompleter;
    _pendingRestore = null;
    _pendingRestoreCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> _restoreNow(EpubLocator locator) async {
    try {
      if (_disposed) return;
      await _bridge.goTo(locator.cfi);
    } catch (_) {
      // Invalid CFIs leave the reader at the start of the book.
    }
  }

  @override
  Future<void> restore(ReadingLocator locator) {
    if (_disposed || locator is! EpubLocator) return Future.value();
    if (!isReady) {
      _pendingRestore = locator;
      final previous = _pendingRestoreCompleter;
      if (previous != null && !previous.isCompleted) previous.complete();
      final completer = Completer<void>();
      _pendingRestoreCompleter = completer;
      return completer.future;
    }
    if (_pendingRestore != null) {
      _pendingRestore = locator;
      return Future.value();
    }
    return _restoreNow(locator);
  }

  @override
  Future<List<ReaderOutlineEntry>> loadOutline() async {
    if (!isReady) return const [];
    return List.unmodifiable(_outline);
  }

  @override
  Future<void> goToOutline(ReaderOutlineEntry entry) async {
    final destination = entry.destination;
    if (_disposed || destination is! String || destination.isEmpty) return;
    try {
      await _bridge.goTo(destination);
    } catch (_) {
      // Broken destinations leave the reader where it is.
    }
  }

  @override
  Future<void> nextPage() async {
    if (_disposed) return;
    try {
      await _bridge.nextPage();
    } catch (_) {
      // The engine owns navigation bounds.
    }
  }

  @override
  Future<void> previousPage() async {
    if (_disposed) return;
    try {
      await _bridge.previousPage();
    } catch (_) {
      // The engine owns navigation bounds.
    }
  }

  EpubReaderStyle? get currentStyle => _style;

  @override
  Future<void> applyStyle(EpubReaderStyle style) async {
    _style = style;
    if (_disposed) return;
    try {
      await _bridge.applyStyle(style);
    } catch (_) {
      // A failed style application keeps the previous engine appearance.
    }
  }

  @override
  Future<void> goToFraction(double fraction) async {
    if (_disposed || !fraction.isFinite) return;
    try {
      await _bridge.goToFraction(fraction.clamp(0.0, 1.0));
    } catch (_) {
      // Invalid fractions leave the reader where it is.
    }
  }

  @override
  ReaderSearchSession createSearchSession() {
    final previous = _activeSearchSession;
    if (previous != null) previous.dispose();
    final session = _UnavailableEpubSearchSession();
    _activeSearchSession = session;
    return session;
  }

  @override
  Future<void> clearSelection() async {
    if (_disposed) return;
    try {
      await _bridge.deselect();
    } catch (_) {
      // A missing engine selection is harmless.
    }
  }

  void _emitCommit() {
    if (!_commitController.isClosed) {
      _commitController.add(null);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _isReady = false;
    final pendingCompleter = _pendingRestoreCompleter;
    _pendingRestore = null;
    _pendingRestoreCompleter = null;
    if (pendingCompleter != null && !pendingCompleter.isCompleted) {
      pendingCompleter.complete();
    }
    final subscription = _eventsSubscription;
    _eventsSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final searchSession = _activeSearchSession;
    _activeSearchSession = null;
    searchSession?.dispose();
    _bridge.dispose();
    if (!_positionController.isClosed) {
      unawaited(_positionController.close());
    }
    if (!_selectionController.isClosed) {
      unawaited(_selectionController.close());
    }
    if (!_commitController.isClosed) {
      unawaited(_commitController.close());
    }
    super.dispose();
  }
}

class _UnavailableEpubSearchSession implements ReaderSearchSession {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  String _query = '';
  Object? _error;
  bool _disposed = false;

  @override
  String get query => _query;

  @override
  int get matchCount => 0;

  @override
  int? get currentIndex => null;

  @override
  bool get isSearching => false;

  @override
  bool get isComplete => true;

  @override
  bool get hasUnavailableText => false;

  @override
  bool get hasPartialText => false;

  @override
  Object? get error => _error;

  @override
  int? get searchingPageNumber => null;

  @override
  int? get totalPageCount => null;

  @override
  double? get progress => null;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  void start(String query) {
    if (_disposed) return;
    _query = query.trim();
    _error = _query.isEmpty ? null : 'EPUB search is not available yet.';
    _notify();
  }

  @override
  void clear() {
    if (_disposed) return;
    _query = '';
    _error = null;
    _notify();
  }

  @override
  Future<void> goToNext() async {}

  @override
  Future<void> goToPrevious() async {}

  void _notify() {
    if (!_disposed && !_changes.isClosed) _changes.add(null);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_changes.close());
  }
}
