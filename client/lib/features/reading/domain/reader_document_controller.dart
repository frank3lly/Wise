import '../../library/domain/book_format.dart';
import 'reader_outline_entry.dart';
import 'reader_position.dart';
import 'reader_search_session.dart';
import 'reader_selection.dart';
import 'reading_locator.dart';

/// The small document interface shared by PDF and EPUB readers.
abstract interface class ReaderDocumentController {
  BookFormat get format;

  /// The document page count when the format provides one.
  int? get pageCount;

  /// Whether the viewer is ready to accept navigation and capture positions.
  bool get isReady;

  /// The latest known position, or null before the viewer is ready.
  ReaderPosition? get position;

  /// Emits whenever the reading position changes.
  Stream<ReaderPosition> get positionStream;

  /// Restores a saved position, waiting for the viewer when necessary.
  Future<void> restore(ReadingLocator locator);

  /// Loads the document outline. Returns an empty list when there is none.
  Future<List<ReaderOutlineEntry>> loadOutline();

  /// Jumps to an outline entry that has a destination.
  Future<void> goToOutline(ReaderOutlineEntry entry);

  /// Creates a search session once the viewer is ready.
  ReaderSearchSession createSearchSession();

  /// The current selection, or null when nothing is selected.
  ReaderSelection? get selection;

  /// Emits selection changes.
  Stream<ReaderSelection?> get selectionStream;

  /// Clears the current selection.
  Future<void> clearSelection();

  void dispose();
}
