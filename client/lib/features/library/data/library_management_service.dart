import '../domain/book_details.dart';
import 'book_repository.dart';
import 'book_storage.dart';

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
  LibraryManagementService({
    required this.repository,
    required this.storage,
  });

  final BookRepository repository;
  final BookStorage storage;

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
