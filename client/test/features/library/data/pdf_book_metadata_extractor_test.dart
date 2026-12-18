import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wise/features/library/data/book_metadata.dart';
import 'package:wise/features/library/data/pdf_book_metadata_extractor.dart';
import 'package:wise/features/library/domain/book_format.dart';

void main() {
  final fixture = File('test/fixtures/sample.pdf');

  test('reads PDF title, author, description, keywords and page count', () async {
    final renderer = FakePdfCoverRenderer(pageCount: 99);
    final extractor = PdfBookMetadataExtractor(coverRenderer: renderer);

    final metadata = await extractor.extract(
      filePath: fixture.path,
      format: BookFormat.pdf,
    );

    expect(metadata.title, 'The Quiet Slope');
    expect(metadata.authorNames, ['Ada Lovelace']);
    expect(metadata.description, 'A short book about wise reading.');
    expect(metadata.pageCount, 1);
    expect(metadata.coverBytes, isNull);
    expect(metadata.coverMimeType, isNull);
    expect(renderer.calls, 1);
  });

  test('falls back to the cover renderer page count and cover bytes', () async {
    final renderer = FakePdfCoverRenderer(
      pageCount: 7,
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF]),
    );
    final extractor = PdfBookMetadataExtractor(coverRenderer: renderer);

    final metadata = await extractor.extract(
      filePath: fixture.path,
      format: BookFormat.pdf,
    );

    expect(metadata.coverBytes, Uint8List.fromList([0xFF, 0xD8, 0xFF]));
    expect(metadata.coverMimeType, 'image/jpeg');
    // The information parser still provides the real page count.
    expect(metadata.pageCount, 1);
  });

  test('keeps metadata when the cover renderer fails', () async {
    final extractor = PdfBookMetadataExtractor(
      coverRenderer: FakePdfCoverRenderer(error: StateError('no renderer')),
    );

    final metadata = await extractor.extract(
      filePath: fixture.path,
      format: BookFormat.pdf,
    );

    expect(metadata.title, 'The Quiet Slope');
    expect(metadata.coverBytes, isNull);
    expect(metadata.pageCount, 1);
  });

  test('falls back to the file name when the PDF has no title', () async {
    final extractor = PdfBookMetadataExtractor(
      coverRenderer: FakePdfCoverRenderer(),
    );

    final metadata = await extractor.extract(
      filePath: File('test/fixtures/untitled.pdf').path,
      format: BookFormat.pdf,
    );

    expect(metadata.title, 'untitled');
    expect(metadata.authorNames, isEmpty);
    expect(metadata.pageCount, 1);
  });

  test('rejects a corrupt PDF', () async {    final directory = await Directory.systemTemp.createTemp('wise_pdf_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'broken.pdf'));
    await file.writeAsBytes('not a pdf at all'.codeUnits);

    final extractor = PdfBookMetadataExtractor(
      coverRenderer: FakePdfCoverRenderer(error: const FormatException('bad')),
    );

    await expectLater(
      extractor.extract(filePath: file.path, format: BookFormat.pdf),
      throwsA(isA<BookMetadataException>()),
    );
  });

  test('an encrypted PDF reports a clear message', () async {
    final extractor = PdfBookMetadataExtractor(
      coverRenderer: FakePdfCoverRenderer(
        error: PdfPasswordExceptionForTest(),
      ),
    );
    final directory = await Directory.systemTemp.createTemp('wise_pdf_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'protected.pdf'));
    await file.writeAsBytes('not readable'.codeUnits);

    await expectLater(
      extractor.extract(filePath: file.path, format: BookFormat.pdf),
      throwsA(
        isA<BookMetadataException>().having(
          (error) => error.message,
          'message',
          contains('Encrypted PDFs'),
        ),
      ),
    );
  });
}

class FakePdfCoverRenderer implements PdfCoverRenderer {
  FakePdfCoverRenderer({this.pageCount = 1, this.bytes, this.error});

  final int pageCount;
  final Uint8List? bytes;
  final Object? error;
  int calls = 0;

  @override
  Future<RenderedPdfCover> render(String filePath) async {
    calls++;
    if (error != null) throw error!;
    return RenderedPdfCover(pageCount: pageCount, bytes: bytes);
  }
}

class PdfPasswordExceptionForTest implements Exception {
  @override
  String toString() => 'PdfPasswordException: password required';
}
