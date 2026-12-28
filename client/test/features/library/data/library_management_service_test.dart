import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_management_service.dart';
import 'package:wise/features/library/domain/book_format.dart';

import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late BookRepository repository;
  late LibraryManagementService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_management_');
    storage = BookStorage(root);
    database = openTestDatabase();
    repository = BookRepository(database);
    service = LibraryManagementService(
      repository: repository,
      storage: storage,
    );
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<String> seedBook() async {
    final file = storage.resolve('books/hash.pdf');
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3]);
    await repository.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 3,
      filePath: 'books/hash.pdf',
    );
    return file.path;
  }

  test('renames the file and persists the new path', () async {
    await seedBook();
    final book = (await repository.getBook('book'))!;

    final path = await service.renameFile(book, 'Quiet Slope');

    expect(path, 'books/Quiet Slope.pdf');
    expect((await repository.getBook('book'))!.filePath, path);
    expect(await storage.resolve(path).exists(), isTrue);
    expect(await storage.resolve('books/hash.pdf').exists(), isFalse);
  });

  test('validates names before touching files', () async {
    await seedBook();
    final book = (await repository.getBook('book'))!;

    await expectLater(
      service.renameFile(book, 'bad/name'),
      throwsA(isA<BookManagementException>()),
    );
    expect(await storage.resolve(book.filePath).exists(), isTrue);
  });

  test('rolls back the file rename when the database write fails', () async {
    await seedBook();
    final book = (await repository.getBook('book'))!;
    final failing = LibraryManagementService(
      repository: FailingPathRepository(database),
      storage: storage,
    );

    await expectLater(
      failing.renameFile(book, 'Quiet Slope'),
      throwsA(isA<BookManagementException>()),
    );
    expect(await storage.resolve('books/hash.pdf').exists(), isTrue);
    expect(await storage.resolve('books/Quiet Slope.pdf').exists(), isFalse);
  });
}

class FailingPathRepository extends BookRepository {
  FailingPathRepository(super.db);

  @override
  Future<void> updateFilePath(String id, String filePath) async {
    throw StateError('db failed');
  }
}
