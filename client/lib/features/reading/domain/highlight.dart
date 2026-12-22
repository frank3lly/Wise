import 'reading_locator.dart';

/// The annotation colours reserved for the reading surface.
enum HighlightColor {
  yellow('yellow', 'Yellow'),
  green('green', 'Green'),
  blue('blue', 'Blue'),
  pink('pink', 'Pink'),
  red('red', 'Red');

  const HighlightColor(this.wireValue, this.label);

  /// The value stored in the database and sent over the API.
  final String wireValue;

  /// The interface label for the colour.
  final String label;

  static HighlightColor fromWire(String value) {
    for (final color in values) {
      if (color.wireValue == value) return color;
    }
    throw ArgumentError.value(value, 'value', 'Unknown highlight color');
  }
}

/// A stored text highlight with an optional note and text snapshot.
class Highlight {
  const Highlight({
    required this.id,
    required this.bookId,
    required this.locator,
    required this.sortIndex,
    required this.color,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.text,
    this.deletedAt,
    this.deviceId,
  });

  final String id;
  final String bookId;
  final ReadingLocator locator;
  final int sortIndex;
  final HighlightColor color;
  final String? note;

  /// Snapshot of the selected text at creation time.
  final String? text;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? deviceId;
}

/// The values needed to create one highlight.
class HighlightDraft {
  const HighlightDraft({
    required this.locator,
    required this.color,
    this.text,
    this.note,
  });

  final ReadingLocator locator;
  final HighlightColor color;
  final String? text;
  final String? note;

  /// Whether the draft has no anchor and should be ignored.
  bool get isEmpty {
    final anchor = locator;
    return switch (anchor) {
      PdfLocator() => anchor.rects.isEmpty,
      EpubLocator() => anchor.cfiRange == null || anchor.cfiRange!.isEmpty,
    };
  }
}
