import 'reading_locator.dart';

/// The current document position and its normalized progress.
class ReaderPosition {
  const ReaderPosition({
    required this.locator,
    required this.percent,
    this.page,
    this.pageCount,
  });

  final ReadingLocator locator;

  /// Progress from 0 to 1.
  final double percent;

  /// One-based layout page for paginated reflowable books when available.
  final int? page;

  /// Total layout pages for paginated reflowable books when available.
  final int? pageCount;

  @override
  bool operator ==(Object other) {
    return other is ReaderPosition &&
        other.locator == locator &&
        other.percent == percent &&
        other.page == page &&
        other.pageCount == pageCount;
  }

  @override
  int get hashCode => Object.hash(locator, percent, page, pageCount);
}
