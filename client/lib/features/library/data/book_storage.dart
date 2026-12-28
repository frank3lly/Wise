import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../domain/book_format.dart';
import 'book_file_picker.dart';

/// A picked book copied into the import staging directory.
class StagedBookFile {
  const StagedBookFile({
    required this.file,
    required this.sha256,
    required this.byteLength,
    required this.format,
    required this.displayName,
  });

  final File file;

  /// Lowercase SHA-256 hexadecimal.
  final String sha256;

  /// Size of the copied bytes.
  final int byteLength;

  final BookFormat format;
  final String displayName;
}

/// Owns the book, cover and import directories under the application support
/// directory. Tests construct it with a temporary root.
class BookStorage {
  BookStorage(this.root);

  final Directory root;

  Directory get booksDirectory => Directory(p.join(root.path, 'books'));
  Directory get coversDirectory => Directory(p.join(root.path, 'covers'));
  Directory get importsDirectory => Directory(p.join(root.path, 'imports'));

  static int _importSequence = 0;

  /// Streams [picked] into `imports/` while hashing it.
  ///
  /// The book is never loaded into memory as a whole, and a failed read leaves
  /// no temporary file behind.
  Future<StagedBookFile> stage(PickedBookFile picked) async {
    await importsDirectory.create(recursive: true);
    final temporary = File(
      p.join(
        importsDirectory.path,
        'import-${DateTime.now().microsecondsSinceEpoch}-${_importSequence++}.part',
      ),
    );

    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    final output = temporary.openWrite();
    var byteLength = 0;

    try {
      await for (final chunk in picked.openRead()) {
        byteLength += chunk.length;
        hashSink.add(chunk);
        output.add(chunk);
      }
      await output.flush();
      await output.close();
      hashSink.close();

      final digest = digestSink.value;
      if (digest == null) {
        throw const FileSystemException('The selected file produced no hash.');
      }

      return StagedBookFile(
        file: temporary,
        sha256: digest.toString(),
        byteLength: byteLength,
        format: picked.format,
        displayName: picked.displayName,
      );
    } catch (_) {
      try {
        await output.close();
      } catch (_) {
        // The sink may already be closed or broken; the file is removed below.
      }
      if (await temporary.exists()) {
        await temporary.delete();
      }
      rethrow;
    }
  }

  /// Moves a staged file into `books/` and returns its relative path.
  ///
  /// Reuses an existing file with the same hash and never exposes a partial
  /// file under `books/`.
  Future<String> promote(StagedBookFile staged) async {
    await booksDirectory.create(recursive: true);
    final finalFile = File(
      p.join(
        booksDirectory.path,
        '${staged.sha256}.${staged.format.extension}',
      ),
    );

    if (await finalFile.exists()) {
      await discard(staged);
      return relativePath(finalFile);
    }

    try {
      await staged.file.rename(finalFile.path);
    } on FileSystemException {
      final partial = File('${finalFile.path}.part');
      try {
        await staged.file.copy(partial.path);
        await partial.rename(finalFile.path);
        await discard(staged);
      } catch (_) {
        if (await partial.exists()) {
          await partial.delete();
        }
        rethrow;
      }
    }

    return relativePath(finalFile);
  }

  /// Deletes a staged temporary file. Missing files are ignored.
  Future<void> discard(StagedBookFile staged) async {
    if (await staged.file.exists()) {
      await staged.file.delete();
    }
  }

  /// Resolves a relative database path inside the application support root.
  File resolve(String relativePath) {
    return File(p.joinAll([root.path, ...relativePath.split('/')]));
  }

  /// Converts an absolute file path to the relative form stored in SQLite.
  String relativePath(File file) {
    final relative = p.relative(file.path, from: root.path);
    return relative.split(p.separator).join('/');
  }

  Future<bool> bookFileExists(String relativePath) {
    return resolve(relativePath).exists();
  }

  /// Renames a book file in place while keeping its format extension.
  ///
  /// Returns the new relative path. Throws a [FileSystemException] when the
  /// source is missing or another book already uses the target name.
  Future<String> renameBookFile({
    required String relativePath,
    required String baseName,
  }) async {
    final source = resolve(relativePath);
    if (!source.existsSync()) {
      throw FileSystemException('The book file is missing.', source.path);
    }

    final extension = p.extension(source.path);
    final target = File(p.join(source.parent.path, '$baseName$extension'));
    if (source.path == target.path) return relativePath;

    if (target.existsSync()) {
      final sameFile =
          p.basename(source.path).toLowerCase() ==
          p.basename(target.path).toLowerCase();
      if (!sameFile) {
        throw FileSystemException(
          'A file with that name already exists.',
          target.path,
        );
      }
      // Case-only renames fail on case-insensitive file systems when the
      // destination is considered to exist. Go through a temporary name.
      final temporary = File(
        p.join(
          source.parent.path,
          '.wise-rename-${DateTime.now().microsecondsSinceEpoch}-$extension',
        ),
      );
      source.renameSync(temporary.path);
      try {
        temporary.renameSync(target.path);
      } catch (_) {
        if (temporary.existsSync()) {
          try {
            temporary.renameSync(source.path);
          } catch (_) {
            // Keep the original error; the temporary file remains recoverable.
          }
        }
        rethrow;
      }
      return this.relativePath(target);
    }

    source.renameSync(target.path);
    return this.relativePath(target);
  }

  /// Deletes a book file. Missing files are ignored.
  Future<void> deleteBookFile(String relativePath) async {
    await _deleteIfPresent(resolve(relativePath));
  }

  /// Writes a cover as `covers/<book id>.<extension>`.
  ///
  /// Returns the relative path stored in the database. JPEG is normalised to
  /// the `.jpg` extension.
  Future<String> saveCover({
    required String bookId,
    required Uint8List bytes,
    required String extension,
  }) async {
    await coversDirectory.create(recursive: true);
    final suffix = _coverExtension(extension);
    final file = File(p.join(coversDirectory.path, '$bookId.$suffix'));
    await file.writeAsBytes(bytes, flush: true);
    return relativePath(file);
  }

  /// Deletes a cover. Missing files and empty paths are ignored.
  Future<void> deleteCover(String? relativePath) async {
    if (relativePath == null || relativePath.isEmpty) return;
    await _deleteIfPresent(resolve(relativePath));
  }

  Future<void> _deleteIfPresent(File file) async {
    if (file.existsSync()) {
      file.deleteSync();
    }
  }

  String _coverExtension(String extension) {
    final normalized = extension.toLowerCase().replaceFirst('.', '');
    return switch (normalized) {
      'jpeg' || 'jpg' => 'jpg',
      'png' => 'png',
      _ => throw ArgumentError.value(
        extension,
        'extension',
        'Covers support JPEG and PNG only',
      ),
    };
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
