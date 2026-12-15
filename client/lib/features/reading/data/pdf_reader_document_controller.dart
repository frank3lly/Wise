import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../library/domain/book_format.dart';
import '../domain/reader_document_controller.dart';
import '../domain/reader_outline_entry.dart';
import '../domain/reader_position.dart';
import '../domain/reader_position_commit_notifier.dart';
import '../domain/reader_search_session.dart';
import '../domain/reader_selection.dart';
import '../domain/reading_locator.dart';
import 'pdf_reader_math.dart';
import 'pdf_reader_search_session.dart';

/// The fit modes exposed by the PDF reader.
enum PdfReaderFitMode {
  fitWidth('Fit width'),
  fitPage('Fit page'),
  actualSize('Actual size');

  const PdfReaderFitMode(this.label);

  final String label;
}

/// The PDF-specific controls layered on the shared document interface.
abstract interface class PdfReaderControls implements Listenable {
  int? get pageCount;

  bool get isReady;

  double get currentZoom;

  Future<void> zoomIn();

  Future<void> zoomOut();

  Future<void> goToPage(int pageNumber);

  PdfReaderFitMode get fitMode;

  void setFitMode(PdfReaderFitMode mode);
}

PdfFitMode pdfFitModeFor(PdfReaderFitMode mode) {
  return switch (mode) {
    PdfReaderFitMode.fitWidth => PdfFitMode.fill,
    PdfReaderFitMode.fitPage => PdfFitMode.fit,
    PdfReaderFitMode.actualSize => PdfFitMode.none,
  };
}

/// [ReaderDocumentController] backed by pdfrx.
class PdfReaderDocumentController extends ChangeNotifier
    implements
        ReaderDocumentController,
        PdfReaderControls,
        ReaderPositionCommitNotifier {
  PdfReaderDocumentController({required this.filePath});

  final String filePath;

  PdfViewerController? _viewer;
  bool _viewerReady = false;
  bool _disposed = false;

  PdfLocator? _pendingRestore;
  Completer<void>? _pendingRestoreCompleter;

  ReaderPosition? _position;
  ReaderSelection? _selection;
  List<ReaderOutlineEntry>? _outline;
  PdfReaderSearchSession? _activeSearchSession;
  int _paintRevision = 0;
  PdfReaderFitMode _fitMode = PdfReaderFitMode.fitWidth;

  int _selectionGeneration = 0;

  final StreamController<ReaderPosition> _positionController =
      StreamController<ReaderPosition>.broadcast();
  final StreamController<ReaderSelection?> _selectionController =
      StreamController<ReaderSelection?>.broadcast();
  final StreamController<void> _commitController =
      StreamController<void>.broadcast();

  @override
  BookFormat get format => BookFormat.pdf;

  @override
  int? get pageCount => isReady ? _viewer!.pageCount : null;

  @override
  bool get isReady {
    if (_disposed || !_viewerReady) return false;
    final viewer = _viewer;
    return viewer != null && viewer.isReady;
  }

  @override
  double get currentZoom {
    if (!isReady) return 1;
    final zoom = _viewer!.currentZoom;
    return zoom.isFinite && zoom > 0 ? zoom : 1;
  }

  @override
  ReaderPosition? get position => _position;

  @override
  Stream<ReaderPosition> get positionStream => _positionController.stream;

  @override
  ReaderSelection? get selection => _selection;

  @override
  Stream<ReaderSelection?> get selectionStream => _selectionController.stream;

  @override
  Stream<void> get positionCommitStream => _commitController.stream;

  @override
  PdfReaderFitMode get fitMode => _fitMode;

  /// Increments when the set of page paint callbacks changes.
  int get paintRevision => _paintRevision;

  /// Page paint callbacks contributed by the active reader tools.
  List<PdfViewerPagePaintCallback> get pagePaintCallbacks => [
    if (_activeSearchSession != null) _activeSearchSession!.paintCallback,
  ];

  /// Attaches the viewer created by the PDF surface.
  void attach(PdfViewerController viewer) {
    if (_disposed) return;
    if (identical(_viewer, viewer)) return;
    _viewer?.removeListener(_handleViewerChanged);
    _viewer = viewer;
    viewer.addListener(_handleViewerChanged);
  }

  /// Marks the viewer as ready. Called from the viewer's ready callback.
  void handleViewerReady() {
    if (_disposed || _viewerReady) return;
    _viewerReady = true;
    final pending = _pendingRestore;
    final completer = _pendingRestoreCompleter;
    _pendingRestore = null;
    _pendingRestoreCompleter = null;

    if (pending != null) {
      unawaited(_finishPendingRestore(pending, completer));
    } else {
      _refreshPosition();
      _notify();
    }
  }

  Future<void> _finishPendingRestore(
    PdfLocator locator,
    Completer<void>? completer,
  ) async {
    try {
      await _applyRestore(locator);
      if (!_disposed) {
        _refreshPosition();
        _notify();
      }
    } catch (_) {
      // The reader remains usable at the default position when restore fails.
    } finally {
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  Future<void> restore(ReadingLocator locator) {
    if (locator is! PdfLocator || _disposed) return Future.value();
    if (!isReady) {
      _pendingRestore = locator;
      final previous = _pendingRestoreCompleter;
      if (previous != null && !previous.isCompleted) previous.complete();
      final completer = Completer<void>();
      _pendingRestoreCompleter = completer;
      return completer.future;
    }
    return _applyRestore(locator);
  }

  Future<void> _applyRestore(PdfLocator locator) async {
    if (!isReady) return;
    final viewer = _viewer;
    if (viewer == null) return;
    final count = viewer.pageCount;
    if (count <= 0) return;
    final layout = viewer.layout;
    if (layout.pageLayouts.isEmpty) return;

    final page = locator.page.clamp(1, count);
    final pageRect = layout.pageLayouts[page - 1];
    final zoom = clampZoom(
      locator.zoom,
      minZoom: viewer.minScale,
      maxZoom: viewer.maxScale,
    );
    final offset = documentOffsetForLocator(
      pageRect: pageRect,
      locator: locator.copyWith(page: page),
    );
    await viewer.goToPosition(
      documentOffset: offset,
      zoom: zoom,
      duration: Duration.zero,
    );
    if (_disposed) return;
    viewer.setCurrentPageNumber(page);
    _refreshPosition();
    _notify();
  }

  @override
  Future<void> goToPage(int pageNumber) async {
    if (!isReady) return;
    final viewer = _viewer;
    if (viewer == null) return;
    final count = viewer.pageCount;
    if (count <= 0) return;
    await viewer.goToPage(pageNumber: pageNumber.clamp(1, count));
    if (_disposed) return;
    _refreshPosition();
    _notify();
  }

  @override
  Future<void> zoomIn() async {
    if (!isReady) return;
    await _viewer!.zoomUp();
  }

  @override
  Future<void> zoomOut() async {
    if (!isReady) return;
    await _viewer!.zoomDown();
  }

  @override
  void setFitMode(PdfReaderFitMode mode) {
    if (_disposed || _fitMode == mode) return;
    _fitMode = mode;
    _notify();
  }

  @override
  Future<List<ReaderOutlineEntry>> loadOutline() async {
    final cached = _outline;
    if (cached != null) return cached;
    if (!isReady) return const [];
    try {
      final nodes =
          await _viewer!.useDocument((document) => document.loadOutline()) ??
          const <PdfOutlineNode>[];
      final entries = [for (final node in nodes) _mapOutlineNode(node)];
      _outline = entries;
      return entries;
    } catch (_) {
      return const [];
    }
  }

  ReaderOutlineEntry _mapOutlineNode(PdfOutlineNode node) {
    return ReaderOutlineEntry(
      title: node.title,
      destination: node.dest,
      children: [for (final child in node.children) _mapOutlineNode(child)],
    );
  }

  @override
  ReaderSearchSession createSearchSession() {
    if (!isReady) {
      throw StateError('The PDF viewer is not ready.');
    }
    final previous = _activeSearchSession;
    if (previous != null) {
      previous.dispose();
    }
    late final PdfReaderSearchSession session;
    session = PdfReaderSearchSession(_viewer!, () {
      if (identical(_activeSearchSession, session)) {
        _activeSearchSession = null;
        _paintRevision++;
        _notify();
      }
    });
    _activeSearchSession = session;
    _paintRevision++;
    _notify();
    return session;
  }

  @override
  Future<void> goToOutline(ReaderOutlineEntry entry) async {
    final destination = entry.destination;
    if (destination is! PdfDest || !isReady) return;
    final viewer = _viewer;
    if (viewer == null) return;
    try {
      final moved = await viewer.goToDest(destination);
      if (!moved) {
        await viewer.goToPage(pageNumber: destination.pageNumber);
      }
      _refreshPosition();
      _notify();
    } catch (_) {
      // A broken outline destination leaves the reader at the current page.
    }
  }

  /// Re-reads the position from the viewer. Used by page/interaction callbacks.
  void refreshPosition() {
    if (_disposed) return;
    _refreshPosition();
    _notify();
  }

  /// Called by the viewer when the current page changes.
  void notifyPageChanged() {
    if (_disposed) return;
    _refreshPosition();
    _notify();
    _emitCommit();
  }

  /// Called by the viewer when a pan, zoom or scroll gesture ends.
  void notifyInteractionEnd() {
    if (_disposed) return;
    _refreshPosition();
    _notify();
    _emitCommit();
  }

  void _emitCommit() {
    if (!_commitController.isClosed) {
      _commitController.add(null);
    }
  }

  /// Converts a pdfrx text selection into normalized page locators.
  Future<void> handleTextSelectionChanged(PdfTextSelection selection) async {
    final generation = ++_selectionGeneration;
    if (_disposed) return;
    if (!isReady) {
      _setSelection(null);
      return;
    }
    try {
      final ranges = await selection.getSelectedTextRanges();
      if (_disposed || generation != _selectionGeneration) return;
      final viewer = _viewer;
      if (viewer == null) return;
      final layout = viewer.layout;
      final pages = viewer.pages;
      final converted = <ReaderSelectionRange>[];
      for (final range in ranges) {
        if (range.text.trim().isEmpty) continue;
        final pageIndex = range.pageNumber - 1;
        if (pageIndex < 0 ||
            pageIndex >= pages.length ||
            pageIndex >= layout.pageLayouts.length) {
          continue;
        }
        final page = pages[pageIndex];
        final pageRect = layout.pageLayouts[pageIndex];
        if (pageRect.width <= 0 || pageRect.height <= 0) continue;
        final localRects = <Rect>[];
        for (final fragment in range.enumerateFragmentBoundingRects()) {
          localRects.add(
            fragment.bounds.toRect(page: page, scaledPageSize: pageRect.size),
          );
        }
        final normalized = normalizePageRects(
          localRects,
          pageSize: pageRect.size,
        );
        if (normalized.isEmpty) continue;
        var minX = double.infinity;
        var minY = double.infinity;
        for (final rect in normalized) {
          if (rect.x < minX) minX = rect.x;
          if (rect.y < minY) minY = rect.y;
        }
        final locator = PdfLocator(
          page: range.pageNumber,
          offsetX: minX,
          offsetY: minY,
          zoom: currentZoom,
          rects: normalized,
        );
        converted.add(ReaderSelectionRange(locator: locator, text: range.text));
      }
      _setSelection(converted.isEmpty ? null : ReaderSelection(converted));
    } catch (_) {
      if (generation == _selectionGeneration && !_disposed) {
        _setSelection(null);
      }
    }
  }

  @override
  Future<void> clearSelection() async {
    _selectionGeneration++;
    if (_disposed) return;
    _setSelection(null);
    if (!isReady) return;
    try {
      await _viewer!.textSelectionDelegate.clearTextSelection();
    } catch (_) {
      // The selection is already clear in the widget state.
    }
  }

  void _setSelection(ReaderSelection? selection) {
    if (_disposed) return;
    _selection = selection;
    if (!_selectionController.isClosed) {
      _selectionController.add(selection);
    }
    _notify();
  }

  void _handleViewerChanged() {
    if (_disposed) return;
    _refreshPosition();
  }

  void _refreshPosition() {
    final next = _capturePosition();
    if (next == null) return;
    if (next == _position) return;
    _position = next;
    if (!_positionController.isClosed) {
      _positionController.add(next);
    }
    _notify();
  }

  ReaderPosition? _capturePosition() {
    if (!isReady) return null;
    final viewer = _viewer;
    if (viewer == null) return null;
    final count = viewer.pageCount;
    if (count <= 0) return null;
    final layout = viewer.layout;
    if (layout.pageLayouts.isEmpty) return null;
    final page = (viewer.pageNumber ?? 1).clamp(1, count);
    final pageRect = layout.pageLayouts[page - 1];
    final offsets = visiblePageOffset(
      pageRect: pageRect,
      visibleRect: viewer.visibleRect,
    );
    final zoom = viewer.currentZoom;
    final locator = PdfLocator(
      page: page,
      offsetX: offsets.x,
      offsetY: offsets.y,
      zoom: zoom.isFinite && zoom > 0 ? zoom : 1,
    );
    return ReaderPosition(
      locator: locator,
      percent: progressPercentForPage(page, count),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _selectionGeneration++;
    _pendingRestoreCompleter?.complete();
    _pendingRestoreCompleter = null;
    final searchSession = _activeSearchSession;
    _activeSearchSession = null;
    searchSession?.dispose();
    _viewer?.removeListener(_handleViewerChanged);
    _viewer = null;
    _positionController.close();
    _selectionController.close();
    _commitController.close();
    super.dispose();
  }
}
