import 'dart:async';
import 'dart:math' as math;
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
  int? _selectedIndex;
  bool _disposed = false;

  @override
  String get query => _query;

  @override
  int get matchCount => _searcher.matches.length;

  @override
  int? get currentIndex => _selectedIndex;

  @override
  List<ReaderSearchOccurrence> get occurrences {
    final matches = _searcher.matches;
    return [
      for (var index = 0; index < matches.length; index++)
        ReaderSearchOccurrence(
          index: index,
          pageNumber: matches[index].pageNumber,
          excerpt: _excerptFor(matches[index]),
        ),
    ];
  }

  String _excerptFor(PdfPageTextRange match) {
    final text = match.pageText.fullText;
    if (text.isEmpty) return match.text;
    final start = math.max(0, match.start - 32);
    final end = math.min(text.length, match.end + 32);
    return text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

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
    _selectedIndex = null;
    _searcher.startTextSearch(
      trimmed,
      caseInsensitive: true,
      goToFirstMatch: false,
      searchImmediately: true,
    );
    _notify();
  }

  @override
  void clear() {
    if (_disposed) return;
    _query = '';
    _selectedIndex = null;
    _searcher.resetTextSearch();
    _notify();
  }

  @override
  Future<void> goToNext() async {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    final current = _selectedIndex;
    _selectedIndex = current == null ? 0 : (current + 1) % count;
    _notify();
  }

  @override
  Future<void> goToPrevious() async {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    final current = _selectedIndex;
    _selectedIndex = current == null ? count - 1 : (current - 1) % count;
    _notify();
  }

  @override
  void selectMatch(int index) {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    _selectedIndex = index.clamp(0, count - 1);
    _notify();
  }

  @override
  Future<void> goToMatch() async {
    if (_disposed) return;
    final count = matchCount;
    if (count == 0) return;
    final index = (_selectedIndex ?? 0).clamp(0, count - 1);
    _selectedIndex = index;
    try {
      await _searcher.goToMatchOfIndex(index);
    } catch (_) {
      // A disappearing document leaves the reader on its current page.
    }
    if (!_disposed) _notify();
  }

  void _handleSearcherChanged() {
    final count = _searcher.matches.length;
    if (count == 0) {
      _selectedIndex = null;
    } else if (_selectedIndex == null) {
      _selectedIndex = 0;
    } else if (_selectedIndex! >= count) {
      _selectedIndex = count - 1;
    }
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
