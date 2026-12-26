import 'dart:async';

/// One search occurrence shown in the search panel.
class ReaderSearchOccurrence {
  const ReaderSearchOccurrence({
    required this.index,
    this.chapterLabel,
    this.pageNumber,
    this.excerpt = '',
  });

  final int index;
  final String? chapterLabel;
  final int? pageNumber;
  final String excerpt;
}

/// An in-document text search session owned by the reader panel.
abstract interface class ReaderSearchSession {
  /// Starts a case-insensitive search for [query].
  void start(String query);

  /// Clears the current search and its painted matches.
  void clear();

  Future<void> goToNext();

  Future<void> goToPrevious();

  /// Selects a match by index without moving the reader.
  void selectMatch(int index);

  /// Moves the reader to the currently selected match.
  Future<void> goToMatch();

  /// Number of retained matches found so far.
  int get matchCount;

  /// Zero-based index of the active match, or null when none is active.
  int? get currentIndex;

  /// Retained matches in reading order for the occurrences list.
  List<ReaderSearchOccurrence> get occurrences;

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
