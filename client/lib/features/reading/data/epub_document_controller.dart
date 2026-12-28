import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../library/domain/book_format.dart';
import '../domain/highlight.dart';
import '../domain/reader_document_controller.dart';
import '../domain/reader_outline_entry.dart';
import '../domain/reader_position.dart';
import '../domain/reader_position_commit_notifier.dart';
import '../domain/reader_search_session.dart';
import '../domain/reader_selection.dart';
import '../domain/reading_locator.dart';
import 'epub_engine_bridge.dart';
import 'epub_reader_search_session.dart';
import 'webview_epub_engine_bridge.dart';

/// EPUB-specific controls layered on the shared document interface.
abstract interface class EpubReaderControls {
  bool get isReady;

  /// The book's declared language from EPUB metadata, when available.
  String? get language;

  bool get canGoNext;

  bool get canGoPrevious;

  /// The current chapter label from the TOC when available.
  String? get currentChapterLabel;

  Future<void> nextPage();

  Future<void> previousPage();

  Future<void> goToFraction(double fraction);

  Future<void> applyStyle(EpubReaderStyle style);

  /// Replaces the persistent highlight annotations drawn by the engine.
  void setHighlights(List<Highlight> highlights);

  /// Emits when the engine reports a tap on a persistent highlight.
  Stream<Highlight> get highlightTapStream;

  /// Emits a user-facing message when a selection cannot be highlighted.
  Stream<String> get selectionRejectedStream;

  /// Emits when the mouse reaches the top or bottom reader edge on desktop.
  Stream<EpubEnginePointerEdge> get pointerEdgeStream;

  /// Moves one end of the custom EPUB selection to viewport CSS coordinates.
  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  });

  /// Resolves actual TOC chapter labels for EPUB CFIs.
  Future<Map<String, String?>> resolveChapterLabels(List<String> cfis);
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
    this.initialPageCount,
  }) : _bridge = bridge ?? WebViewEpubEngineBridge(filePath: filePath) {
    _eventsSubscription = _bridge.events.listen(_handleEvent, onError: (_) {});
    unawaited(_openEngine());
  }

  final String filePath;
  final EpubEngineBridge _bridge;
  final String? bookUrl;
  final int? initialPageCount;

  StreamSubscription<EpubEngineEvent>? _eventsSubscription;
  final StreamController<ReaderPosition> _positionController =
      StreamController<ReaderPosition>.broadcast();
  final StreamController<ReaderSelection?> _selectionController =
      StreamController<ReaderSelection?>.broadcast();
  final StreamController<void> _commitController =
      StreamController<void>.broadcast();
  final StreamController<Highlight> _highlightTapController =
      StreamController<Highlight>.broadcast();
  final StreamController<String> _selectionRejectedController =
      StreamController<String>.broadcast();
  final StreamController<EpubEnginePointerEdge> _pointerEdgeController =
      StreamController<EpubEnginePointerEdge>.broadcast();
  final Map<int, Completer<Map<String, String?>>> _labelRequests = {};
  int _labelRequestId = 0;

  ReaderPosition? _position;
  ReaderSelection? _selection;
  List<ReaderOutlineEntry> _outline = const [];
  EpubLocator? _pendingRestore;
  EpubReaderStyle? _style;
  List<Highlight> _highlights = const [];
  List<EpubHighlightAnnotation> _annotations = const [];
  Completer<void>? _pendingRestoreCompleter;
  ReaderSearchSession? _activeSearchSession;
  double? _fraction;
  String? _currentChapterLabel;
  String? _language;
  Object? _lastError;
  bool _isReady = false;
  bool _disposed = false;

  EpubEngineBridge get bridge => _bridge;

  @override
  String? get language => _language;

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
  Stream<Highlight> get highlightTapStream => _highlightTapController.stream;

  @override
  Stream<String> get selectionRejectedStream =>
      _selectionRejectedController.stream;

  @override
  Stream<EpubEnginePointerEdge> get pointerEdgeStream =>
      _pointerEdgeController.stream;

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
      final pageCount = initialPageCount;
      await bridge.openBook(
        url,
        pageCount: pageCount != null && pageCount >= 1 ? pageCount : null,
      );
    } catch (_) {
      // The surface reports host failures; the controller must not throw.
    }
  }

  void _handleEvent(EpubEngineEvent event) {
    if (_disposed) return;
    switch (event) {
      case EpubEngineReady():
        _outline = [for (final entry in event.toc) _mapTocEntry(entry)];
        _language = event.metadata.language;
        _isReady = true;
        _lastError = null;
        _notify();
        _flushPendingRestore();
        if (_annotations.isNotEmpty) unawaited(_sendAnnotations());
      case EpubEngineRelocated():
        _handleRelocated(event);
      case EpubEngineSelection():
        _handleSelectionEvent(event);
      case EpubEngineAnnotationTap():
        _handleAnnotationTap(event);
      case EpubEngineSelectionRejected():
        _handleSelectionRejected(event);
      case EpubEnginePointerEdge():
        if (!_pointerEdgeController.isClosed) {
          _pointerEdgeController.add(event);
        }
      case EpubEngineChapterLabels():
        final requestId = event.requestId;
        if (requestId == null) return;
        final completer = _labelRequests.remove(requestId);
        if (completer != null && !completer.isCompleted) {
          completer.complete({
            for (final cfi in event.labels.keys) cfi: event.labels[cfi],
          });
        }
      case EpubEngineError():
        _lastError = event.message;
        _completePendingRestore();
        _notify();
      case EpubEngineClosed():
        _isReady = false;
        _notify();
      default:
        return;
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
      _position = ReaderPosition(
        locator: locator,
        percent: percent,
        page: event.page,
        pageCount: event.pageCount,
      );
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

  void _handleSelectionEvent(EpubEngineSelection event) {
    final text = event.text.trim();
    final cfi = event.cfi?.trim();
    final cfiRange = event.cfiRange?.trim();
    final hasCfi = cfi != null && cfi.isNotEmpty;
    final hasRange = cfiRange != null && cfiRange.isNotEmpty;
    if (text.isEmpty && !hasCfi && !hasRange && event.sectionIndex == null) {
      _setSelection(null);
      return;
    }
    if (text.isEmpty || !hasCfi || !hasRange) return;
    try {
      final locator = EpubLocator(
        cfi: cfi,
        cfiRange: cfiRange,
        chapterIndex: event.sectionIndex ?? 0,
        scrollOffset: 0,
      );
      _setSelection(
        ReaderSelection([
          ReaderSelectionRange(locator: locator, text: text),
        ], layout: event.layout),
      );
    } catch (_) {
      // Malformed CFIs are ignored without crashing the reader.
    }
  }

  void _handleSelectionRejected(EpubEngineSelectionRejected event) {
    if (_disposed || _selectionRejectedController.isClosed) return;
    _selectionRejectedController.add(event.message);
  }

  void _setSelection(ReaderSelection? selection) {
    if (_disposed) return;
    if (_selection == null && selection == null) return;
    _selection = selection;
    if (!_selectionController.isClosed) {
      _selectionController.add(selection);
    }
    _notify();
  }

  void _handleAnnotationTap(EpubEngineAnnotationTap event) {
    Highlight? match;
    final id = event.id;
    if (id != null && id.isNotEmpty) {
      for (final highlight in _highlights) {
        if (highlight.id == id) {
          match = highlight;
          break;
        }
      }
    }
    if (match == null) {
      for (final highlight in _highlights) {
        final locator = highlight.locator;
        if (locator is EpubLocator && locator.cfiRange == event.cfiRange) {
          match = highlight;
          break;
        }
      }
    }
    if (match != null && !_highlightTapController.isClosed) {
      _highlightTapController.add(match);
    }
  }

  @override
  void setHighlights(List<Highlight> highlights) {
    if (_disposed) return;
    _highlights = List.unmodifiable(highlights);
    _annotations = [
      for (final highlight in highlights)
        if (highlight.locator case final EpubLocator locator
            when locator.cfiRange != null && locator.cfiRange!.isNotEmpty)
          EpubHighlightAnnotation(
            id: highlight.id,
            cfiRange: locator.cfiRange!,
            color: highlight.color,
          ),
    ];
    if (isReady) unawaited(_sendAnnotations());
  }

  Future<void> _sendAnnotations() async {
    if (_disposed) return;
    try {
      await _bridge.setAnnotations(_annotations);
    } catch (_) {
      // Annotation overlays must never interrupt reading.
    }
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
    final session = EpubReaderSearchSession(bridge: _bridge);
    _activeSearchSession = session;
    return session;
  }

  @override
  Future<void> clearSelection() async {
    if (_disposed) return;
    _setSelection(null);
    try {
      await _bridge.deselect();
    } catch (_) {
      // A missing engine selection is harmless.
    }
  }

  @override
  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  }) async {
    if (_disposed) return;
    try {
      await _bridge.adjustSelection(handle, x, y, allowPageTurn: allowPageTurn);
    } catch (_) {
      // Selection adjustment failures leave the current range in place.
    }
  }

  @override
  Future<Map<String, String?>> resolveChapterLabels(List<String> cfis) async {
    if (_disposed || cfis.isEmpty) return const {};
    final unique = cfis.where((cfi) => cfi.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return const {};
    final requestId = ++_labelRequestId;
    final completer = Completer<Map<String, String?>>();
    _labelRequests[requestId] = completer;
    try {
      await _bridge.resolveChapterLabels(unique, requestId: requestId);
      final result = await completer.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          _labelRequests.remove(requestId);
          return const <String, String?>{};
        },
      );
      return {
        for (final cfi in unique)
          if (result[cfi] case final label? when label.isNotEmpty) cfi: label,
      };
    } catch (_) {
      _labelRequests.remove(requestId);
      return const {};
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
    if (!_highlightTapController.isClosed) {
      unawaited(_highlightTapController.close());
    }
    if (!_selectionRejectedController.isClosed) {
      unawaited(_selectionRejectedController.close());
    }
    if (!_pointerEdgeController.isClosed) {
      unawaited(_pointerEdgeController.close());
    }
    for (final completer in _labelRequests.values) {
      if (!completer.isCompleted) completer.complete(const {});
    }
    _labelRequests.clear();
    _highlights = const [];
    _annotations = const [];
    super.dispose();
  }
}
