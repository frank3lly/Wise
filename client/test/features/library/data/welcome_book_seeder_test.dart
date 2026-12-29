import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/welcome_book_seeder.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';

import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late BookRepository repository;
  late Uint8List bytes;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_welcome_');
    storage = BookStorage(root);
    database = openTestDatabase();
    repository = BookRepository(database, clock: TestClock().call);
    bytes = await File(WelcomeBookSeeder.defaultAssetPath).readAsBytes();
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  WelcomeBookSeeder seeder() {
    return WelcomeBookSeeder(
      storage: storage,
      repository: repository,
      loadBytes: () async => bytes,
    );
  }

  test(
    'seeds the bundled welcome guide once with metadata and cover',
    () async {
      await seeder().ensureSeeded();
      await seeder().ensureSeeded();

      final rows = await database.select(database.books).get();
      expect(rows, hasLength(1));

      final book = await repository.getBook(WelcomeBookSeeder.defaultBookId);
      expect(book, isNotNull);
      expect(book!.title, WelcomeBookSeeder.fallbackTitle);
      expect(book.authors.map((author) => author.name), ['Wise']);
      expect(book.description, 'A one-page quick tour of Wise.');
      expect(book.format, BookFormat.epub);
      expect(book.status, ReadingStatus.toRead);
      expect(book.pageCount, 1);
      expect(book.fileHash, sha256.convert(bytes).toString());
      expect(book.filePath, 'books/${book.fileHash}.epub');
      expect(book.coverPath, isNotNull);

      final storedBook = storage.resolve(book.filePath);
      final storedCover = storage.resolve(book.coverPath!);
      expect(await storedBook.exists(), isTrue);
      expect(await storedBook.readAsBytes(), bytes);
      expect(await storedCover.exists(), isTrue);
      expect(await storedCover.length(), greaterThan(0));
    },
  );

  test('does not re-add the welcome guide after it is removed', () async {
    await seeder().ensureSeeded();
    await repository.softDelete(WelcomeBookSeeder.defaultBookId);
    await seeder().ensureSeeded();

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(1));
    expect(rows.single.deletedAt, isNotNull);
  });

  testWidgets('bundled welcome EPUB is available through the app bundle', (
    tester,
  ) async {
    final data = await rootBundle.load(WelcomeBookSeeder.defaultAssetPath);
    expect(data.lengthInBytes, bytes.length);
  });
}
