import 'reading_locator.dart';

/// A saved reading position with an optional label.
class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.locator,
    required this.sortIndex,
    required this.createdAt,
    required this.updatedAt,
    this.label,
    this.deletedAt,
    this.deviceId,
  });

  final String id;
  final String bookId;
  final ReadingLocator locator;
  final int sortIndex;
  final String? label;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? deviceId;
}
