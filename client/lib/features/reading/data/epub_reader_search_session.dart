import 'dart:async';
import 'dart:math' as math;

import '../domain/reader_search_session.dart';
import 'epub_engine_bridge.dart';

/// [ReaderSearchSession] backed by the EPUB engine search events.
class EpubReaderSearchSession implements ReaderSearchSession {
  EpubReaderSearchSession({required EpubEngineBridge bridge})
    : _bridge = bridge {
    _eventsSubscription = bridge.events.listen(_handleEvent, onError: (_) {});
  }

  final EpubEngineBridge _bridge;
  StreamSubscription<EpubEngineEvent>? _eventsSubscription;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  final List<EpubSearchResult> _results = [];
  String _query = '';
  int? _currentIndex;
  bool _isSearching = false;
  bool _isComplete = false;
  bool _hasUnavailableText = false;
  bool _hasPartialText = false;
  Object? _error;
  double? _progress;
  int _textlessSections = 0;
  bool _disposed = false;

  @override
  String get query => _query;

  @override
  int get matchCount => _results.length;

  @override
  int? get currentIndex => _currentIndex;

  @override
  List<ReaderSearchOccurrence> get occurrences {
    return [
      for (var index = 0; index < _results.length; index++)
        ReaderSearchOccurrence(
          index: index,
          chapterLabel: _results[index].chapterLabel,
          pageNumber: _results[index].page,
          excerpt: _results[index].excerpt.trim(),
        ),
    ];
  }

  @override
  bool get isSearching => _isSearching;

  @override
  bool get isComplete => _isComplete;

  @override
  bool get hasUnavailableText => _hasUnavailableText;

  @override
  bool get hasPartialText => _hasPartialText;

  @override
  Object? get error => _error;

  @override
  int? get searchingPageNumber => null;

  @override
  int? get totalPageCount => null;

  @override
  double? get progress => _progress;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  void start(String query) {
    if (_disposed) return;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    _query = trimmed;
    _results.clear();
    _currentIndex = null;
    _isSearching = true;
    _isComplete = false;
    _hasUnavailableText = false;
    _hasPartialText = false;
    _error = null;
    _progress = 0;
    _textlessSections = 0;
    _notify();
    unawaited(_runSearch(trimmed));
  }

  Future<void> _runSearch(String query) async {
    try {
      await _bridge.search(query);
    } catch (error) {
      if (_disposed || query != _query) return;
      _error = error;
      _isSearching = false;
      _notify();
    }
  }

  void _handleEvent(EpubEngineEvent event) {
    if (_disposed) return;
    switch (event) {
      case EpubEngineSearchStarted():
        if (event.query != _query) return;
        _isSearching = true;
        _notify();
      case EpubEngineSearchProgress():
        if (event.query != _query) return;
        _progress = event.progress;
        if (event.hasText == false) _textlessSections++;
        _notify();
      case EpubEngineSearchResults():
        if (event.query != _query) return;
        _results.addAll(event.results);
        _currentIndex ??= _results.isEmpty ? null : 0;
        _notify();
      case EpubEngineSearchComplete():
        if (event.query != _query) return;
        _isSearching = false;
        _isComplete = true;
        _progress = 1;
        final textless = math.max(event.textlessSections, _textlessSections);
        _hasPartialText = _results.isNotEmpty && textless > 0;
        _hasUnavailableText = _results.isEmpty && textless > 0;
        _notify();
      case EpubEngineError():
        if (event.command != 'search') return;
        _error = event.message;
        _isSearching = false;
        _notify();
      case EpubEngineSearchCleared():
        return;
      default:
        return;
    }
  }

  Future<void> _jumpTo(String cfi) async {
    try {
      await _bridge.goToSearchResult(cfi);
    } catch (error) {
      if (_disposed) return;
      _error = error;
      _notify();
    }
  }

  @override
  Future<void> goToNext() async {
    if (_disposed || _results.isEmpty) return;
    final next = _currentIndex == null
        ? 0
        : (_currentIndex! + 1) % _results.length;
    _currentIndex = next;
    _notify();
  }

  @override
  Future<void> goToPrevious() async {
    if (_disposed || _results.isEmpty) return;
    final previous = _currentIndex == null
        ? _results.length - 1
        : (_currentIndex! - 1 + _results.length) % _results.length;
    _currentIndex = previous;
    _notify();
  }

  @override
  void selectMatch(int index) {
    if (_disposed || _results.isEmpty) return;
    _currentIndex = index.clamp(0, _results.length - 1);
    _notify();
  }

  @override
  Future<void> goToMatch() async {
    if (_disposed || _results.isEmpty) return;
    final index = (_currentIndex ?? 0).clamp(0, _results.length - 1);
    _currentIndex = index;
    _notify();
    await _jumpTo(_results[index].cfi);
  }

  @override
  void clear() {
    if (_disposed) return;
    _resetState();
    _notify();
    unawaited(_clearEngineSearch());
  }

  Future<void> _clearEngineSearch() async {
    try {
      await _bridge.clearSearch();
    } catch (_) {
      // Clearing an already disposed engine is harmless.
    }
  }

  void _resetState() {
    _query = '';
    _results.clear();
    _currentIndex = null;
    _isSearching = false;
    _isComplete = false;
    _hasUnavailableText = false;
    _hasPartialText = false;
    _error = null;
    _progress = null;
    _textlessSections = 0;
  }

  void _notify() {
    if (_disposed || _changes.isClosed) return;
    _changes.add(null);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final subscription = _eventsSubscription;
    _eventsSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    unawaited(_clearEngineSearch());
    _resetState();
    unawaited(_changes.close());
  }
}
