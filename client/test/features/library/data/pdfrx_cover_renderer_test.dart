import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wise/features/library/data/pdf_book_metadata_extractor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renders a real first-page PDF cover with pdfrx', () async {
    final cache = await Directory.systemTemp.createTemp('wise_pdfrx_');
    addTearDown(() => cache.delete(recursive: true));
    Pdfrx.cacheDirectoryPath = cache.path;

    final cover = await const PdfrxCoverRenderer().render(
      File('test/fixtures/sample.pdf').absolute.path,
    );

    expect(cover.pageCount, 1);
    expect(cover.bytes, isNotNull);
    expect(cover.bytes!.take(2), [0xFF, 0xD8]);
  });
}
