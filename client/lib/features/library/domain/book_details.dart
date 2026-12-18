import 'author_summary.dart';
import 'book_format.dart';
import 'reading_status.dart';

/// The complete stored record for one book.
class BookDetails {
  const BookDetails({
    required this.id,
    required this.title,
    required this.authors,
    required this.format,
    required this.status,
    required this.fileHash,
    required this.fileSize,
    required this.filePath,
    required this.createdAt,
    required this.updatedAt,
    required this.importedAt,
    this.subtitle,
    this.description,
    this.rating,
    this.pageCount,
    this.wordCount,
    this.coverPath,
    this.startedAt,
    this.finishedAt,
    this.deletedAt,
    this.lastOpenedAt,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? description;

  /// Authors in their stored order.
  final List<AuthorSummary> authors;

  final BookFormat format;
  final ReadingStatus status;
  final int? rating;
  final int? pageCount;
  final int? wordCount;

  /// Lowercase SHA-256 hexadecimal.
  final String fileHash;

  /// File size in bytes.
  final int fileSize;

  /// Path relative to the application support directory.
  final String filePath;

  /// Path relative to the application support directory.
  final String? coverPath;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime importedAt;
  final DateTime? lastOpenedAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  String get authorLine {
    if (authors.isEmpty) return 'Unknown author';
    return authors.map((author) => author.name).join(', ');
  }
}
