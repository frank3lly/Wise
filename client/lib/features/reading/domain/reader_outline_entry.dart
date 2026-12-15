/// One entry in a document outline.
class ReaderOutlineEntry {
  const ReaderOutlineEntry({
    required this.title,
    this.children = const [],
    this.destination,
  });

  final String title;
  final List<ReaderOutlineEntry> children;

  /// The document implementation's opaque destination. Null when the entry
  /// has no jump target.
  final Object? destination;

  bool get canJump => destination != null;
}
