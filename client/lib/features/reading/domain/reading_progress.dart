import 'reading_locator.dart';

/// The saved reading position for one book.
class ReadingProgress {
  const ReadingProgress({
    required this.id,
    required this.bookId,
    required this.locator,
    required this.percent,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.deviceId,
  });

  final String id;
  final String bookId;
  final ReadingLocator locator;

  /// Normalized progress from 0 to 1.
  final double percent;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? deviceId;
}
