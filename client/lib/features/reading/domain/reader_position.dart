import 'reading_locator.dart';

/// The current document position and its normalized progress.
class ReaderPosition {
  const ReaderPosition({required this.locator, required this.percent});

  final ReadingLocator locator;

  /// Progress from 0 to 1.
  final double percent;

  @override
  bool operator ==(Object other) {
    return other is ReaderPosition &&
        other.locator == locator &&
        other.percent == percent;
  }

  @override
  int get hashCode => Object.hash(locator, percent);
}
