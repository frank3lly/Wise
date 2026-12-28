import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/library/data/book_storage.dart';

void main() {
  late Directory root;
  late BookStorage storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_storage_');
    storage = BookStorage(root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('renames a book file and preserves its extension', () async {
    final file = storage.resolve('books/hash.pdf');
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3]);

    final renamed = await storage.renameBookFile(
      relativePath: 'books/hash.pdf',
      baseName: 'The Quiet Slope',
    );

    expect(renamed, 'books/The Quiet Slope.pdf');
    expect(await file.exists(), isFalse);
    final target = storage.resolve(renamed);
    expect(await target.exists(), isTrue);
    expect(await target.readAsBytes(), [1, 2, 3]);
  });

  test('rejects a rename that would overwrite another file', () async {
    final directory = storage.booksDirectory;
    await directory.create(recursive: true);
    await File('${directory.path}/one.pdf').writeAsBytes([1]);
    await File('${directory.path}/two.pdf').writeAsBytes([2]);

    await expectLater(
      storage.renameBookFile(relativePath: 'books/one.pdf', baseName: 'two'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await storage.resolve('books/one.pdf').exists(), isTrue);
    expect(await storage.resolve('books/two.pdf').readAsBytes(), [2]);
  });

  test('reports a missing source file', () async {
    await expectLater(
      storage.renameBookFile(
        relativePath: 'books/missing.epub',
        baseName: 'New',
      ),
      throwsA(isA<FileSystemException>()),
    );
  });
}
