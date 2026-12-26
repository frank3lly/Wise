// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/epub_document_controller.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_document_controller.dart';
import 'package:wise/features/reading/domain/reader_outline_entry.dart';
import 'package:wise/features/reading/domain/reader_position.dart';
import 'package:wise/features/reading/domain/reader_position_commit_notifier.dart';
import 'package:wise/features/reading/domain/reader_search_session.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import 'fake_reader.dart';

/// In-memory EPUB controller used by widget tests.
class FakeEpubDocumentController extends ChangeNotifier
    implements
        ReaderDocumentController,
        EpubReaderControls,
        ReaderPositionCommitNotifier {
  FakeEpubDocumentController({
    bool isReady = true,
    bool canGoNext = true,
    bool canGoPrevious = false,
    String? currentChapterLabel,
    this.bookLanguage,
    List<ReaderOutlineEntry> outlineEntries = const [],
  }) : _isReady = isReady,
       _canGoNext = canGoNext,
       _canGoPrevious = canGoPrevious,
       _currentChapterLabel = currentChapterLabel,
       outlineEntries = List.of(outlineEntries) {
    if (_isReady) {
      _position = ReaderPosition(
        locator: EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0),
        percent: 0.05,
      );
    }
  }

  bool _isReady;
  bool _canGoNext;
  bool _canGoPrevious;
  String? _currentChapterLabel;
  String? bookLanguage;
  List<ReaderOutlineEntry> outlineEntries;
  ReaderPosition? _position;
  ReaderSelection? _selection;
  bool disposed = false;

  final List<ReadingLocator> restoreCalls = [];
  final List<double> goToFractionCalls = [];
  final List<EpubReaderStyle> applyStyleCalls = [];
  final List<List<Highlight>> setHighlightsCalls = [];
  final List<ReaderOutlineEntry> jumpedOutline = [];
  int nextPageCalls = 0;
  int previousPageCalls = 0;
  int clearSelectionCalls = 0;
  final List<(String, double, double)> adjustSelectionCalls = [];
  final Map<String, String?> chapterLabels = {};
  final List<List<String>> resolveChapterLabelsCalls = [];
  int commitCount = 0;
  ReaderSearchSession? searchSession;
  Completer<void>? restoreGate;
  bool failRestore = false;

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

  @override
  BookFormat get format => BookFormat.epub;

  @override
  int? get pageCount => null;

  @override
  bool get isReady => _isReady;

  @override
  String? get language => bookLanguage;

  set isReady(bool value) {
    _isReady = value;
    notifyListeners();
  }

  @override
  bool get canGoNext => _canGoNext;

  set canGoNext(bool value) {
    _canGoNext = value;
    notifyListeners();
  }

  @override
  bool get canGoPrevious => _canGoPrevious;

  set canGoPrevious(bool value) {
    _canGoPrevious = value;
    notifyListeners();
  }

  @override
  String? get currentChapterLabel => _currentChapterLabel;

  set currentChapterLabel(String? value) {
    _currentChapterLabel = value;
    notifyListeners();
  }

  @override
  ReaderPosition? get position => _position;

  @override
  Stream<ReaderPosition> get positionStream => _positionController.stream;

  @override
  Stream<void> get positionCommitStream => _commitController.stream;

  @override
  Stream<Highlight> get highlightTapStream => _highlightTapController.stream;

  @override
  Stream<String> get selectionRejectedStream =>
      _selectionRejectedController.stream;

  @override
  Stream<EpubEnginePointerEdge> get pointerEdgeStream =>
      _pointerEdgeController.stream;

  @override
  ReaderSelection? get selection => _selection;

  @override
  Stream<ReaderSelection?> get selectionStream => _selectionController.stream;

  @override
  Future<void> restore(ReadingLocator locator) async {
    restoreCalls.add(locator);
    final gate = restoreGate;
    if (gate != null) await gate.future;
    if (failRestore) throw StateError('restore failed');
    if (locator is EpubLocator) {
      emitPosition(locator: locator, percent: _position?.percent ?? 0.05);
    }
  }

  @override
  Future<List<ReaderOutlineEntry>> loadOutline() async {
    return List.of(outlineEntries);
  }

  @override
  Future<void> goToOutline(ReaderOutlineEntry entry) async {
    jumpedOutline.add(entry);
    final destination = entry.destination;
    if (destination is String && destination.isNotEmpty) {
      restoreCalls.add(EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3));
    }
  }

  @override
  ReaderSearchSession createSearchSession() {
    final session = searchSession ?? FakeEpubSearchSession();
    searchSession = session;
    return session;
  }

  @override
  Future<void> nextPage() async {
    nextPageCalls++;
  }

  @override
  Future<void> previousPage() async {
    previousPageCalls++;
  }

  @override
  Future<void> goToFraction(double fraction) async {
    goToFractionCalls.add(fraction);
  }

  @override
  Future<void> applyStyle(EpubReaderStyle style) async {
    applyStyleCalls.add(style);
  }

  @override
  void setHighlights(List<Highlight> highlights) {
    setHighlightsCalls.add(List.of(highlights));
  }

  void emitHighlightTap(Highlight highlight) {
    if (!_highlightTapController.isClosed) {
      _highlightTapController.add(highlight);
    }
  }

  void emitSelectionRejected(String message) {
    if (!_selectionRejectedController.isClosed) {
      _selectionRejectedController.add(message);
    }
  }

  @override
  Future<void> clearSelection() async {
    clearSelectionCalls++;
    emitSelection(null);
  }

  @override
  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  }) async {
    adjustSelectionCalls.add((handle, x, y));
  }

  @override
  Future<Map<String, String?>> resolveChapterLabels(List<String> cfis) async {
    resolveChapterLabelsCalls.add(List.of(cfis));
    return {for (final cfi in cfis) cfi: chapterLabels[cfi]};
  }

  void emitPointerEdge(String edge) {
    if (!disposed && !_pointerEdgeController.isClosed) {
      _pointerEdgeController.add(EpubEnginePointerEdge(edge: edge));
    }
  }

  void emitPosition({
    required EpubLocator locator,
    double percent = 0.05,
    int? page,
    int? pageCount,
    bool commit = false,
  }) {
    _position = ReaderPosition(
      locator: locator,
      percent: percent,
      page: page,
      pageCount: pageCount,
    );
    if (!_positionController.isClosed) {
      _positionController.add(_position!);
    }
    if (commit && !_commitController.isClosed) _commitController.add(null);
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
    if (!_commitController.isClosed) _commitController.add(null);
  }

  @override
  void dispose() {
    if (disposed) return;
    disposed = true;
    _positionController.close();
    _selectionController.close();
    _commitController.close();
    _highlightTapController.close();
    _selectionRejectedController.close();
    _pointerEdgeController.close();
    super.dispose();
  }
}

class FakeEpubSearchSession implements ReaderSearchSession {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  @override
  String query = '';
  @override
  int matchCount = 0;
  @override
  int? currentIndex;
  @override
  List<ReaderSearchOccurrence> get occurrences =>
      occurrencesOverride ??
      [
        for (var index = 0; index < matchCount; index++)
          ReaderSearchOccurrence(
            index: index,
            pageNumber: index + 1,
            excerpt: query,
          ),
      ];
  @override
  bool isSearching = false;
  @override
  bool isComplete = false;
  @override
  bool hasUnavailableText = false;
  @override
  bool hasPartialText = false;
  @override
  Object? error;
  @override
  int? searchingPageNumber;
  @override
  int? totalPageCount;
  @override
  double? progress;
  @override
  Stream<void> get changes => _changes.stream;
  final List<String> startCalls = [];
  int clearCalls = 0;
  int nextCalls = 0;
  int previousCalls = 0;
  int goToMatchCalls = 0;
  final List<int> selectMatchCalls = [];
  bool disposed = false;
  List<ReaderSearchOccurrence>? occurrencesOverride;

  @override
  void start(String query) {
    startCalls.add(query);
    this.query = query;
    _notify();
  }

  @override
  void clear() {
    clearCalls++;
    query = '';
    matchCount = 0;
    currentIndex = null;
    occurrencesOverride = null;
    isSearching = false;
    isComplete = false;
    hasUnavailableText = false;
    hasPartialText = false;
    error = null;
    progress = null;
    _notify();
  }

  @override
  Future<void> goToNext() async {
    nextCalls++;
    if (matchCount > 0) {
      currentIndex = currentIndex == null
          ? 0
          : (currentIndex! + 1) % matchCount;
    }
    _notify();
  }

  @override
  Future<void> goToPrevious() async {
    previousCalls++;
    if (matchCount > 0) {
      currentIndex = currentIndex == null
          ? matchCount - 1
          : (currentIndex! - 1 + matchCount) % matchCount;
    }
    _notify();
  }

  @override
  @override
  void selectMatch(int index) {
    selectMatchCalls.add(index);
    if (matchCount > 0) {
      currentIndex = index.clamp(0, matchCount - 1);
      _notify();
    }
  }

  @override
  Future<void> goToMatch() async {
    goToMatchCalls++;
    _notify();
  }

  void notifyListeners() => _notify();

  void _notify() {
    if (!disposed && !_changes.isClosed) _changes.add(null);
  }

  @override
  void dispose() {
    if (disposed) return;
    disposed = true;
    _changes.close();
  }
}

/// A stand-in for the native EPUB WebView surface.
class FakeEpubSurface extends StatelessWidget {
  const FakeEpubSurface({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('fake-epub-surface'),
      color: AppColorsForTests.surface,
      alignment: Alignment.center,
      child: const Text('Fake EPUB surface'),
    );
  }
}
