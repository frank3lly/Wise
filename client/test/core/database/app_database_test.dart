import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/domain/book_format.dart';

void main() {
  test('a file database keeps its rows across a close and reopen', () async {
    final directory = await Directory.systemTemp.createTemp('wise_db_test_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'wise.sqlite'));

    var database = AppDatabase(NativeDatabase(file));
    await database.into(database.books).insert(
      BooksCompanion.insert(
        id: 'book-1',
        title: 'Persistent book',
        format: BookFormat.pdf,
        fileHash: 'a' * 64,
        fileSize: 10,
        filePath: 'books/a.pdf',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
        importedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await database.into(database.authors).insert(
      AuthorsCompanion.insert(
        id: 'author-1',
        name: 'Persistent author',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await database.close();

    database = AppDatabase(NativeDatabase(file));
    addTearDown(database.close);

    final book = await database.select(database.books).getSingle();
    final author = await database.select(database.authors).getSingle();

    expect(book.title, 'Persistent book');
    expect(book.format, BookFormat.pdf);
    expect(book.status.wireValue, 'to_read');
    expect(book.createdAt, DateTime.utc(2026, 1, 1));
    expect(author.name, 'Persistent author');
  });

  test('date-time columns are stored as ISO 8601 text', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    await database.into(database.books).insert(
      BooksCompanion.insert(
        id: 'book-1',
        title: 'Text dates',
        format: BookFormat.epub,
        fileHash: 'b' * 64,
        fileSize: 20,
        filePath: 'books/b.epub',
        createdAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
        updatedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
        importedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
      ),
    );

    final row = await database
        .customSelect('SELECT created_at FROM books')
        .getSingle();
    expect(row.data['created_at'], '2026-02-03T04:05:06.000Z');
  });
}
