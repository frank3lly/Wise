import 'reading_locator.dart';

/// One selected page range with its locator and selected text.
class ReaderSelectionRange {
  const ReaderSelectionRange({required this.locator, required this.text});

  final ReadingLocator locator;
  final String text;
}

/// The current document selection, split into page ranges.
class ReaderSelection {
  const ReaderSelection(this.ranges, {this.layout});

  static const ReaderSelection empty = ReaderSelection([]);

  final List<ReaderSelectionRange> ranges;

  /// Viewport geometry when the EPUB engine uses custom selection handles.
  final ReaderSelectionLayout? layout;

  bool get isEmpty => ranges.isEmpty;
  bool get isNotEmpty => ranges.isNotEmpty;

  String get text => ranges.map((range) => range.text).join();
}

/// Which end of a custom EPUB text selection is being dragged.
enum ReaderSelectionHandle { start, end }

/// One viewport rectangle occupied by the current selection.
class ReaderSelectionRect {
  const ReaderSelectionRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;
}

/// One point in the reading surface viewport coordinate space.
class ReaderSelectionPoint {
  const ReaderSelectionPoint({required this.x, required this.y});

  final double x;
  final double y;
}

/// Geometry reported by the EPUB engine for the current selection.
class ReaderSelectionLayout {
  const ReaderSelectionLayout({
    required this.boxes,
    required this.start,
    required this.end,
    required this.viewportWidth,
    required this.viewportHeight,
    this.customSelection = false,
  });

  final List<ReaderSelectionRect> boxes;
  final ReaderSelectionPoint start;
  final ReaderSelectionPoint end;
  final double viewportWidth;
  final double viewportHeight;

  /// True when the engine uses Flutter-drawn selection boxes and handles.
  final bool customSelection;
}
