import 'book_format.dart';
import 'reading_status.dart';

/// The fields the library shelf needs for one book.
class LibraryBook {
  const LibraryBook({
    required this.id,
    required this.title,
    required this.authors,
    required this.format,
    required this.status,
    required this.importedAt,
    this.subtitle,
    this.rating,
    this.pageCount,
    this.coverPath,
    this.lastOpenedAt,
  });

  final String id;
  final String title;
  final String? subtitle;

  /// Author names in their stored order.
  final List<String> authors;

  final BookFormat format;
  final ReadingStatus status;
  final int? rating;
  final int? pageCount;

  /// Path relative to the application support directory.
  final String? coverPath;

  final DateTime importedAt;
  final DateTime? lastOpenedAt;

  /// The date the recent order uses: last opened when present, else imported.
  DateTime get recentAt => lastOpenedAt ?? importedAt;

  String get authorLine => authors.isEmpty ? 'Unknown author' : authors.join(', ');
}
