import 'dart:async';

/// An in-document text search session owned by the reader panel.
abstract interface class ReaderSearchSession {
  /// Starts a case-insensitive search for [query].
  void start(String query);

  /// Clears the current search and its painted matches.
  void clear();

  Future<void> goToNext();

  Future<void> goToPrevious();

  /// Moves the reader to the currently selected match.
  Future<void> goToMatch();

  /// Number of retained matches found so far.
  int get matchCount;

  /// Zero-based index of the active match, or null when none is active.
  int? get currentIndex;

  bool get isSearching;

  /// Whether every page was scanned without missing text.
  bool get isComplete;

  /// Whether scanning stopped because pages had no extractable text and no
  /// matches were found.
  bool get hasUnavailableText;

  /// Whether matches were found on text pages but some pages had no text.
  bool get hasPartialText;

  Object? get error;

  int? get searchingPageNumber;

  int? get totalPageCount;

  double? get progress;

  String get query;

  Stream<void> get changes;

  void dispose();
}
