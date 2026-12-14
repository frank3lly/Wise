import 'package:wise/features/library/data/book_metadata.dart';
import 'package:wise/features/library/domain/book_format.dart';

/// A metadata extractor that returns prepared values and counts calls.
class FakeBookMetadataExtractor implements BookMetadataExtractor {
  FakeBookMetadataExtractor([
    this.metadata = const ExtractedBookMetadata(),
  ]);

  ExtractedBookMetadata metadata;
  int calls = 0;
  String? lastFilePath;
  BookFormat? lastFormat;

  @override
  Future<ExtractedBookMetadata> extract({
    required String filePath,
    required BookFormat format,
  }) async {
    calls++;
    lastFilePath = filePath;
    lastFormat = format;
    return metadata;
  }
}
