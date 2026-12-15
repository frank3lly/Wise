import 'dart:async';
import 'dart:ui';

import 'package:pdfrx/pdfrx.dart';

import '../domain/reader_search_session.dart';

/// [ReaderSearchSession] backed by pdfrx's [PdfTextSearcher].
class PdfReaderSearchSession implements ReaderSearchSession {
  PdfReaderSearchSession(this._viewer, [this._onDispose]) {
    _searcher = PdfTextSearcher(_viewer);
    _removeListener = _searcher.addListener(_handleSearcherChanged);
  }

  final PdfViewerController _viewer;
  final void Function()? _onDispose;
  late final PdfTextSearcher _searcher;
  late final VoidCallback _removeListener;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  String _query = '';
  bool _disposed = false;

  @override
  String get query => _query;

  @override
  int get matchCount => _searcher.matches.length;

  @override
  int? get currentIndex => _searcher.currentIndex;

  @override
  bool get isSearching => _searcher.isSearching;

  @override
  bool get isComplete => _searcher.isSearchComplete;

  bool get _scanStopped =>
      !_searcher.isSearching &&
      _searcher.searchError == null &&
      !_searcher.isResultLimitReached;

  @override
  bool get hasUnavailableText =>
      !_disposed &&
      _searcher.pattern != null &&
      _scanStopped &&
      matchCount == 0 &&
      !_searcher.isSearchComplete;

  @override
  bool get hasPartialText =>
      !_disposed &&
      matchCount > 0 &&
      _scanStopped &&
      !_searcher.isSearchComplete;

  @override
  Object? get error => _searcher.searchError;

  @override
  int? get searchingPageNumber => _searcher.searchingPageNumber;

  @override
  int? get totalPageCount => _searcher.totalPageCount;

  @override
  double? get progress => _searcher.searchProgress;

  @override
  Stream<void> get changes => _changes.stream;

  /// The pdfrx paint callback that draws the current search matches.
  PdfViewerPagePaintCallback get paintCallback =>
      _searcher.pageTextMatchPaintCallback;

  @override
  void start(String query) {
    if (_disposed) return;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    _query = trimmed;
    _searcher.startTextSearch(
      trimmed,
      caseInsensitive: true,
      goToFirstMatch: true,
      searchImmediately: true,
    );
    _notify();
  }

  @override
  void clear() {
    if (_disposed) return;
    _query = '';
    _searcher.resetTextSearch();
    _notify();
  }

  @override
  Future<void> goToNext() async {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    final current = _searcher.currentIndex;
    final nextIndex = current == null ? 0 : (current + 1) % count;
    await _searcher.goToMatchOfIndex(nextIndex);
  }

  @override
  Future<void> goToPrevious() async {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    final current = _searcher.currentIndex;
    final previousIndex = current == null ? count - 1 : (current - 1) % count;
    await _searcher.goToMatchOfIndex(
      previousIndex < 0 ? count - 1 : previousIndex,
    );
  }

  void _handleSearcherChanged() {
    _notify();
  }

  void _notify() {
    if (_disposed || _changes.isClosed) return;
    _changes.add(null);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _removeListener();
    _searcher.resetTextSearch();
    _searcher.dispose();
    _changes.close();
    _onDispose?.call();
  }
}
