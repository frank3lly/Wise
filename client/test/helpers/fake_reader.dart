import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/pdf_reader_document_controller.dart';
import 'package:wise/features/reading/domain/reader_document_controller.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/domain/reader_position.dart';
import 'package:wise/features/reading/domain/reader_position_commit_notifier.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

/// An in-memory reader controller used by widget tests.
class FakeReaderDocumentController extends ChangeNotifier
    implements
        ReaderDocumentController,
        PdfReaderControls,
        ReaderPositionCommitNotifier {
  FakeReaderDocumentController({
    this.format = BookFormat.pdf,
    int? pageCount = 12,
    bool isReady = true,
    double currentZoom = 1,
  }) : _pageCount = pageCount,
       _isReady = isReady,
       _currentZoom = currentZoom {
    if (isReady && pageCount != null && pageCount > 0) {
      _position = ReaderPosition(
        locator: PdfLocator(page: 1, offsetX: 0, offsetY: 0, zoom: currentZoom),
        percent: 1 / pageCount,
      );
    }
  }

  @override
  final BookFormat format;

  int? _pageCount;
  bool _isReady;
  double _currentZoom;
  PdfReaderFitMode _fitMode = PdfReaderFitMode.fitWidth;
  ReaderPosition? _position;
  ReaderSelection? _selection;
  bool disposed = false;

  List<ReadingLocator> restoreCalls = [];
  Completer<void>? restoreGate;
  int commitCount = 0;
  List<int> goToPageCalls = [];
  List<ReaderOutlineEntry> outlineEntries = const [];
  int loadOutlineCalls = 0;
  ReaderOutlineEntry? jumpedOutline;
  int zoomInCalls = 0;
  int zoomOutCalls = 0;
  List<PdfReaderFitMode> fitModeCalls = [];
  int clearSelectionCalls = 0;

  final StreamController<ReaderPosition> _positionController =
      StreamController<ReaderPosition>.broadcast();
  final StreamController<ReaderSelection?> _selectionController =
      StreamController<ReaderSelection?>.broadcast();
  final StreamController<void> _commitController =
      StreamController<void>.broadcast();

  @override
  Stream<void> get positionCommitStream => _commitController.stream;

  @override
  int? get pageCount => _pageCount;

  set pageCount(int? value) {
    _pageCount = value;
    notifyListeners();
  }

  @override
  bool get isReady => _isReady;

  set isReady(bool value) {
    _isReady = value;
    notifyListeners();
  }

  @override
  double get currentZoom => _currentZoom;

  @override
  PdfReaderFitMode get fitMode => _fitMode;

  @override
  ReaderPosition? get position => _position;

  @override
  Stream<ReaderPosition> get positionStream => _positionController.stream;

  @override
  ReaderSelection? get selection => _selection;

  @override
  Stream<ReaderSelection?> get selectionStream => _selectionController.stream;

  @override
  Future<void> restore(ReadingLocator locator) async {
    restoreCalls.add(locator);
    final gate = restoreGate;
    if (gate != null) await gate.future;
    if (locator is! PdfLocator) return;
    final count = _pageCount ?? 0;
    final page = count > 0 ? locator.page.clamp(1, count) : locator.page;
    emitPosition(
      PdfLocator(
        page: page,
        offsetX: locator.offsetX,
        offsetY: locator.offsetY,
        zoom: locator.zoom,
        rects: locator.rects,
      ),
    );
  }

  @override
  Future<List<ReaderOutlineEntry>> loadOutline() async {
    loadOutlineCalls++;
    return outlineEntries;
  }

  @override
  Future<void> goToOutline(ReaderOutlineEntry entry) async {
    jumpedOutline = entry;
    final destination = entry.destination;
    if (destination is int) {
      await goToPage(destination);
    }
  }

  @override
  Future<void> goToPage(int pageNumber) async {
    final count = _pageCount;
    final page = count != null && count > 0
        ? pageNumber.clamp(1, count)
        : pageNumber;
    goToPageCalls.add(page);
    final current = _position?.locator;
    emitPosition(
      current is PdfLocator
          ? current.copyWith(page: page)
          : PdfLocator(page: page, offsetX: 0, offsetY: 0, zoom: _currentZoom),
    );
  }

  @override
  Future<void> zoomIn() async {
    zoomInCalls++;
    _currentZoom = _currentZoom * 1.25;
    notifyListeners();
  }

  @override
  Future<void> zoomOut() async {
    zoomOutCalls++;
    _currentZoom = _currentZoom / 1.25;
    notifyListeners();
  }

  @override
  void setFitMode(PdfReaderFitMode mode) {
    _fitMode = mode;
    fitModeCalls.add(mode);
    notifyListeners();
  }

  @override
  Future<void> clearSelection() async {
    clearSelectionCalls++;
    emitSelection(null);
  }

  void emitPosition(PdfLocator locator) {
    final count = _pageCount;
    final percent = count != null && count > 0
        ? (locator.page.clamp(1, count) / count).clamp(0.0, 1.0)
        : 0.0;
    _position = ReaderPosition(locator: locator, percent: percent);
    if (!_positionController.isClosed) {
      _positionController.add(_position!);
    }
    notifyListeners();
  }

  void emitSelection(ReaderSelection? selection) {
    _selection = selection;
    if (!_selectionController.isClosed) {
      _selectionController.add(selection);
    }
    notifyListeners();
  }

  void emitCommit() {
    commitCount++;
    if (!_commitController.isClosed) {
      _commitController.add(null);
    }
  }

  @override
  void dispose() {
    if (disposed) return;
    disposed = true;
    _positionController.close();
    _selectionController.close();
    _commitController.close();
    super.dispose();
  }
}

/// A stand-in for the native PDF surface.
class FakeReaderSurface extends StatelessWidget {
  const FakeReaderSurface({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('fake-reader-surface'),
      color: AppColorsForTests.surface,
      alignment: Alignment.center,
      child: const Text('Fake PDF surface'),
    );
  }
}

abstract final class AppColorsForTests {
  static const Color surface = Color(0xFF101010);
}
