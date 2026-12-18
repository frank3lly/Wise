import 'reading_locator.dart';

/// One selected page range with its locator and selected text.
class ReaderSelectionRange {
  const ReaderSelectionRange({required this.locator, required this.text});

  final ReadingLocator locator;
  final String text;
}

/// The current document selection, split into page ranges.
class ReaderSelection {
  const ReaderSelection(this.ranges);

  static const ReaderSelection empty = ReaderSelection([]);

  final List<ReaderSelectionRange> ranges;

  bool get isEmpty => ranges.isEmpty;
  bool get isNotEmpty => ranges.isNotEmpty;

  String get text => ranges.map((range) => range.text).join();
}
