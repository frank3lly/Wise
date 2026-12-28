import 'dart:async';

import 'package:wise/features/reading/data/epub_engine_bridge.dart';

/// In-memory EPUB bridge used by controller and reader tests.
class FakeEpubEngineBridge implements EpubEngineBridge, EpubBookUrlProvider {
  final StreamController<EpubEngineEvent> _events =
      StreamController<EpubEngineEvent>.broadcast();

  Uri bookUri = Uri.parse('http://127.0.0.1:4123/book/test-token');
  final List<String> openBookCalls = [];
  final List<int?> openBookPageCounts = [];
  final List<String> goToCalls = [];
  final List<double> goToFractionCalls = [];
  final List<EpubReaderStyle> applyStyleCalls = [];
  final List<String> searchCalls = [];
  final List<String> goToSearchResultCalls = [];
  final List<List<EpubHighlightAnnotation>> setAnnotationsCalls = [];
  int clearSearchCalls = 0;
  int prepareBookUrlCalls = 0;
  int nextPageCalls = 0;
  int previousPageCalls = 0;
  int requestTocCalls = 0;
  final List<(String, double, double)> adjustSelectionCalls = [];
  final List<bool> adjustSelectionAllowPageTurnCalls = [];
  final List<(List<String>, int)> resolveChapterLabelsCalls = [];
  int deselectCalls = 0;
  int disposeCalls = 0;
  bool disposed = false;
  bool failGoTo = false;
  bool failOpen = false;

  @override
  Stream<EpubEngineEvent> get events => _events.stream;

  @override
  Future<Uri> prepareBookUrl() async {
    prepareBookUrlCalls++;
    return bookUri;
  }

  @override
  Future<void> openBook(String bookUrl, {int? pageCount}) async {
    if (failOpen) throw StateError('open failed');
    openBookCalls.add(bookUrl);
    openBookPageCounts.add(pageCount);
  }

  @override
  Future<void> goTo(String target) async {
    goToCalls.add(target);
    if (failGoTo) throw StateError('goTo failed');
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
  Future<void> requestToc() async {
    requestTocCalls++;
  }

  @override
  Future<void> applyStyle(EpubReaderStyle style) async {
    applyStyleCalls.add(style);
  }

  @override
  Future<void> search(String query) async {
    searchCalls.add(query);
  }

  @override
  Future<void> clearSearch() async {
    clearSearchCalls++;
  }

  @override
  Future<void> goToSearchResult(String cfi) async {
    goToSearchResultCalls.add(cfi);
  }

  @override
  Future<void> setAnnotations(List<EpubHighlightAnnotation> annotations) async {
    setAnnotationsCalls.add(List.of(annotations));
  }

  @override
  Future<void> deselect() async {
    deselectCalls++;
  }

  @override
  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  }) async {
    adjustSelectionCalls.add((handle, x, y));
    adjustSelectionAllowPageTurnCalls.add(allowPageTurn);
  }

  void emitReady({
    String title = 'The Quiet Slope',
    String author = 'Ada Lovelace',
    String? language = 'en',
    List<EpubTocEntry> toc = const [],
  }) {
    if (disposed) return;
    _events.add(
      EpubEngineReady(
        metadata: EpubBookMetadata(
          title: title,
          author: author,
          language: language,
        ),
        toc: toc,
      ),
    );
  }

  void emitRelocated({
    String cfi = 'epubcfi(/6/2!/4/2)',
    int sectionIndex = 0,
    double fraction = 0.0,
    String? tocLabel,
    int? page,
    int? pageCount,
  }) {
    if (disposed) return;
    _events.add(
      EpubEngineRelocated(
        cfi: cfi,
        sectionIndex: sectionIndex,
        fraction: fraction,
        tocLabel: tocLabel,
        page: page,
        pageCount: pageCount,
      ),
    );
  }

  @override
  Future<void> resolveChapterLabels(
    List<String> cfis, {
    required int requestId,
  }) async {
    resolveChapterLabelsCalls.add((List.of(cfis), requestId));
  }

  void emitChapterLabels(Map<String, String?> labels, {int? requestId}) {
    if (disposed) return;
    _events.add(
      EpubEngineChapterLabels(
        requestId: requestId,
        labels: {
          for (final entry in labels.entries)
            if (entry.value != null) entry.key: entry.value!,
        },
      ),
    );
  }

  void emitPointerEdge(String edge) {
    if (disposed) return;
    _events.add(EpubEnginePointerEdge(edge: edge));
  }

  void emitError(String message, {String? command}) {
    if (disposed) return;
    _events.add(EpubEngineError(message: message, command: command));
  }

  void emitEvent(EpubEngineEvent event) {
    if (disposed) return;
    _events.add(event);
  }

  void emitClosed({String? reason}) {
    if (disposed) return;
    _events.add(EpubEngineClosed(reason: reason));
  }

  @override
  void dispose() {
    if (disposed) return;
    disposed = true;
    disposeCalls++;
    unawaited(_events.close());
  }
}
