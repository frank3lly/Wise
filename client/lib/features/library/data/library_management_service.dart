import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/book_details.dart';
import '../domain/book_file_name.dart';
import 'book_repository.dart';
import 'book_storage.dart';

/// A user-facing failure while managing a book file.
class BookManagementException implements Exception {
  const BookManagementException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The outcome of removing a book from the library.
class BookRemovalResult {
  const BookRemovalResult({this.fileError, this.coverError});

  final String? fileError;
  final String? coverError;

  bool get hasFileError => fileError != null;
  bool get hasCoverError => coverError != null;
  bool get hasFailures => hasFileError || hasCoverError;
}

/// Coordinates the library tombstone with deleting the local files.
///
/// The database write happens first. Deleting a file afterwards can fail
/// without bringing the removed book back to the shelf.
class LibraryManagementService {
  LibraryManagementService({required this.repository, required this.storage});

  final BookRepository repository;
  final BookStorage storage;

  /// Renames the stored book file and updates the database path.
  ///
  /// The file rename is reverted when the database update fails so both stay
  /// consistent.
  Future<String> renameFile(BookDetails book, String input) async {
    final validation = validateBookFileBaseName(input, book.format);
    if (validation != null) throw BookManagementException(validation);
    final baseName = normalizeBookFileBaseName(input, book.format);

    final String newPath;
    try {
      newPath = await storage.renameBookFile(
        relativePath: book.filePath,
        baseName: baseName,
      );
    } on FileSystemException catch (error) {
      final message = error.message.toLowerCase();
      if (message.contains('missing')) {
        throw const BookManagementException('The book file is missing.');
      }
      if (message.contains('already exists')) {
        throw const BookManagementException(
          'A file with that name already exists.',
        );
      }
      throw const BookManagementException('The file could not be renamed.');
    } catch (_) {
      throw const BookManagementException('The file could not be renamed.');
    }

    if (newPath == book.filePath) return newPath;
    try {
      await repository.updateFilePath(book.id, newPath);
    } catch (_) {
      try {
        await storage.renameBookFile(
          relativePath: newPath,
          baseName: p.basenameWithoutExtension(book.filePath),
        );
      } catch (_) {
        // The original save failure is reported below.
      }
      throw const BookManagementException('The file could not be renamed.');
    }
    return newPath;
  }

  Future<BookRemovalResult> remove(BookDetails book) async {
    await repository.softDelete(book.id);

    String? fileError;
    try {
      await storage.deleteBookFile(book.filePath);
    } catch (error) {
      fileError = error.toString();
    }

    String? coverError;
    if (book.coverPath != null && book.coverPath!.isNotEmpty) {
      try {
        await storage.deleteCover(book.coverPath);
      } catch (error) {
        coverError = error.toString();
      }
    }

    return BookRemovalResult(fileError: fileError, coverError: coverError);
  }
}
