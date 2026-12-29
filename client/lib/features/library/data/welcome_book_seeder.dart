import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/book_format.dart';
import '../domain/reading_status.dart';
import 'book_repository.dart';
import 'book_storage.dart';
import 'epub_book_metadata_extractor.dart';

/// Adds the bundled one-page Welcome to Wise EPUB to the library once.
class WelcomeBookSeeder {
  const WelcomeBookSeeder({
    required this.storage,
    required this.repository,
    required this.loadBytes,
  });

  static const String defaultAssetPath = 'assets/welcome/welcome_to_wise.epub';
  static const String defaultBookId = 'welcome-to-wise';
  static const String fallbackTitle = 'klk welcome to Wise!!';

  final BookStorage storage;
  final BookRepository repository;
  final Future<Uint8List> Function() loadBytes;

  /// Seeds the welcome guide unless its record already exists.
  ///
  /// Tombstoned records are respected, so a user who removes the guide does
  /// not get it added again on the next launch.
  Future<void> ensureSeeded() async {
    if (await repository.hasBookRecord(defaultBookId)) return;

    final bytes = await loadBytes();
    final hash = sha256.convert(bytes).toString();
    final relativePath = 'books/$hash.epub';
    final target = storage.resolve(relativePath);
    String? coverPath;

    try {
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes, flush: true);

      final metadata = await const EpubBookMetadataExtractor().extract(
        filePath: target.path,
        format: BookFormat.epub,
      );
      if (metadata.coverBytes != null && metadata.coverMimeType != null) {
        coverPath = await storage.saveCover(
          bookId: defaultBookId,
          bytes: metadata.coverBytes!,
          extension: metadata.coverMimeType == 'image/png' ? 'png' : 'jpg',
        );
      }

      await repository.insertImportedBook(
        id: defaultBookId,
        title: metadata.title?.trim().isNotEmpty == true
            ? metadata.title!.trim()
            : fallbackTitle,
        description: metadata.description,
        authors: metadata.authorNames,
        pageCount: 1,
        coverPath: coverPath,
        format: BookFormat.epub,
        fileHash: hash,
        fileSize: bytes.length,
        filePath: relativePath,
        status: ReadingStatus.toRead,
      );
    } catch (_) {
      await storage.deleteCover(coverPath);
      await storage.deleteBookFile(relativePath);
      rethrow;
    }
  }
}
