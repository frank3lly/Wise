import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/library/data/epub_chapter_label_resolver.dart';

void main() {
  test('maps spine sections to the same TOC labels as the reader', () async {
    final labels = await const EpubChapterLabelResolver().resolve(
      File('test/fixtures/reader.epub').path,
    );

    expect(labels[0], 'Chapter 1: The Beginning');
    expect(labels[1], 'Chapter 2: The Ridge');
    expect(labels[2], 'Chapter 3: The Slope');
    expect(labels[3], 'Chapter 4: The Orchard');
    expect(labels[4], 'Chapter 5: The Return');
  });

  test('returns an empty map for unreadable files', () async {
    final directory = await Directory.systemTemp.createTemp('wise_labels_');
    addTearDown(() => directory.delete(recursive: true));
    final broken = File('${directory.path}/broken.epub');
    await broken.writeAsBytes([1, 2, 3]);

    expect(
      await const EpubChapterLabelResolver().resolve(broken.path),
      isEmpty,
    );
    expect(
      await const EpubChapterLabelResolver().resolve(
        '${directory.path}/missing.epub',
      ),
      isEmpty,
    );
  });
}
