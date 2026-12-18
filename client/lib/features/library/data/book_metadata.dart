import 'dart:typed_data';

import '../domain/book_format.dart';

/// Metadata read from a book file before it is stored.
class ExtractedBookMetadata {
  const ExtractedBookMetadata({
    this.title,
    this.subtitle,
    this.description,
    this.authorNames = const [],
    this.pageCount,
    this.wordCount,
    this.coverBytes,
    this.coverMimeType,
  });

  final String? title;
  final String? subtitle;
  final String? description;

  /// Author names in document order, empty names removed.
  final List<String> authorNames;

  final int? pageCount;
  final int? wordCount;

  /// Encoded cover image bytes, or null when the file has no usable cover.
  final Uint8List? coverBytes;

  /// `image/jpeg` or `image/png` when [coverBytes] is present.
  final String? coverMimeType;
}

/// A file that cannot be parsed as the expected book format.
class BookMetadataException implements Exception {
  const BookMetadataException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads metadata from one book format.
abstract interface class BookMetadataExtractor {
  Future<ExtractedBookMetadata> extract({
    required String filePath,
    required BookFormat format,
  });
}
