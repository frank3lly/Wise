import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:wise/features/library/data/book_metadata.dart';
import 'package:wise/features/library/data/epub_book_metadata_extractor.dart';
import 'package:wise/features/library/domain/book_format.dart';

void main() {
  test('reads EPUB title, creators, description and cover', () async {
    final metadata = await const EpubBookMetadataExtractor().extract(
      filePath: File('test/fixtures/sample.epub').path,
      format: BookFormat.epub,
    );

    expect(metadata.title, 'The Quiet Slope');
    expect(metadata.authorNames, ['Ada Lovelace', 'Grace Hopper']);
    expect(metadata.description, 'A quiet book about & wise reading.');
    expect(metadata.pageCount, isNull);
    expect(metadata.wordCount, isNull);
    expect(metadata.coverBytes, isNotNull);
    expect(metadata.coverMimeType, 'image/jpeg');

    final cover = img.decodeImage(metadata.coverBytes!);
    expect(cover, isNotNull);
    expect(cover!.width, 600);
    expect(cover.height, 900);
    expect(metadata.coverBytes!.take(2), [0xFF, 0xD8]);
  });

  test('a missing cover leaves the cover empty', () async {
    final metadata = await const EpubBookMetadataExtractor().extract(
      filePath: File('test/fixtures/no_cover.epub').path,
      format: BookFormat.epub,
    );

    expect(metadata.title, 'The Quiet Slope');
    expect(metadata.authorNames, hasLength(2));
    expect(metadata.coverBytes, isNull);
    expect(metadata.coverMimeType, isNull);
  });

  test('rejects a corrupt EPUB', () async {
    final directory = await Directory.systemTemp.createTemp('wise_epub_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'broken.epub'));
    await file.writeAsBytes(Uint8List.fromList([1, 2, 3, 4, 5]));

    await expectLater(
      const EpubBookMetadataExtractor().extract(
        filePath: file.path,
        format: BookFormat.epub,
      ),
      throwsA(isA<BookMetadataException>()),
    );
  });

  test('rejects an EPUB that declares encryption', () async {
    await expectLater(
      const EpubBookMetadataExtractor().extract(
        filePath: File('test/fixtures/encrypted.epub').path,
        format: BookFormat.epub,
      ),
      throwsA(
        isA<BookMetadataException>().having(
          (error) => error.message,
          'message',
          contains('Encrypted EPUBs'),
        ),
      ),
    );
  });

  test('rejects the wrong format', () async {
    await expectLater(
      const EpubBookMetadataExtractor().extract(
        filePath: File('test/fixtures/sample.pdf').path,
        format: BookFormat.pdf,
      ),
      throwsA(isA<BookMetadataException>()),
    );
  });
}
