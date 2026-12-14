import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:uuid/uuid.dart';

import '../domain/book_format.dart';
import '../domain/book_title.dart';
import '../domain/library_book.dart';
import '../domain/reading_status.dart';
import 'book_file_picker.dart';
import 'book_metadata.dart';
import 'book_repository.dart';
import 'book_storage.dart';
import 'epub_book_metadata_extractor.dart';
import 'pdf_book_metadata_extractor.dart';

/// The phase the import service is currently in.
enum ImportStage { idle, picking, copying, saving }

/// A snapshot of the import service while it works through selected files.
class ImportProgress {
  const ImportProgress({
    required this.stage,
    this.currentFile,
    this.remaining = 0,
    this.total = 0,
  });

  const ImportProgress.idle()
    : stage = ImportStage.idle,
      currentFile = null,
      remaining = 0,
      total = 0;

  final ImportStage stage;

  /// The display name of the file being processed.
  final String? currentFile;

  /// Files still waiting after the current one.
  final int remaining;

  /// Files selected for this import.
  final int total;

  bool get isBusy => stage != ImportStage.idle;
}

/// One file that could not be imported.
class ImportFailure {
  const ImportFailure(this.displayName, this.message);

  final String displayName;
  final String message;
}

/// The outcome of an import run.
class ImportReport {
  const ImportReport({
    this.imported = const [],
    this.duplicates = const [],
    this.failures = const [],
  });

  static const ImportReport empty = ImportReport();

  /// Newly created books.
  final List<LibraryBook> imported;

  /// Files that matched an active book already in the library.
  final List<LibraryBook> duplicates;

  /// Files that could not be imported.
  final List<ImportFailure> failures;

  bool get isEmpty => imported.isEmpty && duplicates.isEmpty && failures.isEmpty;

  int get total => imported.length + duplicates.length + failures.length;
}

/// Picks book files, copies them into application storage and records them.
class BookImportService {
  BookImportService({
    required this.picker,
    required this.storage,
    required this.repository,
    BookMetadataExtractor Function(BookFormat)? metadataExtractor,
    Uuid? uuid,
    DateTime Function()? clock,
  }) : _metadataExtractor = metadataExtractor ?? defaultMetadataExtractor,
       _uuid = uuid ?? const Uuid(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  final BookFilePicker picker;
  final BookStorage storage;
  final BookRepository repository;
  final BookMetadataExtractor Function(BookFormat) _metadataExtractor;
  final Uuid _uuid;
  final DateTime Function() _clock;

  /// The current progress. UI widgets can listen to this value directly.
  final ValueNotifier<ImportProgress> progress = ValueNotifier(
    const ImportProgress.idle(),
  );

  bool _busy = false;

  /// Emits the current progress first, then every change.
  Stream<ImportProgress> get progressStream {
    late StreamController<ImportProgress> controller;
    VoidCallback? listener;
    controller = StreamController<ImportProgress>(
      onListen: () {
        controller.add(progress.value);
        listener = () => controller.add(progress.value);
        progress.addListener(listener!);
      },
      onCancel: () {
        if (listener != null) progress.removeListener(listener!);
        listener = null;
      },
    );
    return controller.stream;
  }

  /// Opens the picker and imports the selected files.
  Future<ImportReport> pickAndImport() async {
    if (_busy) return ImportReport.empty;
    _busy = true;
    try {
      _emit(const ImportProgress(stage: ImportStage.picking));
      final List<PickedBookFile> files;
      try {
        files = await picker.pickBooks();
      } catch (_) {
        return const ImportReport(
          failures: [
            ImportFailure('Import', 'The file picker could not be opened.'),
          ],
        );
      }
      if (files.isEmpty) return ImportReport.empty;
      return await _importAll(files);
    } finally {
      _busy = false;
      _emit(const ImportProgress.idle());
    }
  }

  /// Imports specific files, one at a time and in order.
  Future<ImportReport> importFiles(List<PickedBookFile> files) async {
    if (_busy) return ImportReport.empty;
    _busy = true;
    try {
      return await _importAll(files);
    } finally {
      _busy = false;
      _emit(const ImportProgress.idle());
    }
  }

  Future<ImportReport> _importAll(List<PickedBookFile> files) async {
    final imported = <LibraryBook>[];
    final duplicates = <LibraryBook>[];
    final failures = <ImportFailure>[];

    for (var index = 0; index < files.length; index++) {
      final file = files[index];
      final remaining = files.length - index - 1;
      _emit(
        ImportProgress(
          stage: ImportStage.copying,
          currentFile: file.displayName,
          remaining: remaining,
          total: files.length,
        ),
      );

      final outcome = await _importOne(file, remaining, files.length);
      switch (outcome) {
        case _ImportedBook(:final book):
          imported.add(book);
        case _DuplicateBook(:final book):
          duplicates.add(book);
        case _FailedBook(:final failure):
          failures.add(failure);
      }
    }

    return ImportReport(
      imported: imported,
      duplicates: duplicates,
      failures: failures,
    );
  }

  Future<_FileOutcome> _importOne(
    PickedBookFile file,
    int remaining,
    int total,
  ) async {
    final format = BookFormat.fromFileName(file.displayName);
    if (format == null || format != file.format) {
      return _FailedBook(
        ImportFailure(
          file.displayName,
          'Only PDF and EPUB files can be imported.',
        ),
      );
    }

    final StagedBookFile staged;
    try {
      staged = await storage.stage(file);
    } catch (_) {
      return _FailedBook(
        ImportFailure(file.displayName, 'The file could not be read.'),
      );
    }

    try {
      final existing = await repository.findActiveByFileIdentity(
        staged.sha256,
        format,
      );
      if (existing != null) {
        final details = await repository.getBook(existing.id);
        final hasFile =
            details != null &&
            await storage.bookFileExists(details.filePath);
        if (!hasFile) {
          await storage.promote(staged);
        }
        return _DuplicateBook(existing);
      }

      final String relativePath;
      try {
        relativePath = await storage.promote(staged);
      } catch (_) {
        return _FailedBook(
          ImportFailure(file.displayName, 'The book file could not be stored.'),
        );
      }

      final id = _uuid.v4();
      final fallbackTitle = titleFromFileName(file.displayName);

      _emit(
        ImportProgress(
          stage: ImportStage.saving,
          currentFile: file.displayName,
          remaining: remaining,
          total: total,
        ),
      );

      final ExtractedBookMetadata metadata;
      try {
        metadata = await _metadataExtractor(format).extract(
          filePath: storage.resolve(relativePath).path,
          format: format,
        );
      } on BookMetadataException catch (error) {
        await storage.deleteBookFile(relativePath);
        return _FailedBook(ImportFailure(file.displayName, error.message));
      } catch (_) {
        await storage.deleteBookFile(relativePath);
        return _FailedBook(
          ImportFailure(
            file.displayName,
            'The book metadata could not be read.',
          ),
        );
      }

      String? coverPath;
      if (metadata.coverBytes != null && metadata.coverMimeType != null) {
        try {
          coverPath = await storage.saveCover(
            bookId: id,
            bytes: metadata.coverBytes!,
            extension: metadata.coverMimeType == 'image/png' ? 'png' : 'jpg',
          );
        } catch (_) {
          // The book is still useful without its cover.
          coverPath = null;
        }
      }

      final title = _usableTitle(metadata.title) ?? fallbackTitle;
      try {
        await repository.insertImportedBook(
          id: id,
          title: title,
          subtitle: metadata.subtitle,
          description: metadata.description,
          authors: metadata.authorNames,
          pageCount: metadata.pageCount,
          wordCount: metadata.wordCount,
          coverPath: coverPath,
          format: format,
          fileHash: staged.sha256,
          fileSize: staged.byteLength,
          filePath: relativePath,
          status: ReadingStatus.toRead,
        );
      } catch (_) {
        await storage.deleteCover(coverPath);
        await storage.deleteBookFile(relativePath);
        return _FailedBook(
          ImportFailure(file.displayName, 'The book could not be saved.'),
        );
      }

      final saved = await repository.findActiveByFileIdentity(
        staged.sha256,
        format,
      );
      return _ImportedBook(
        saved ??
            LibraryBook(
              id: id,
              title: title,
              authors: metadata.authorNames,
              format: format,
              status: ReadingStatus.toRead,
              pageCount: metadata.pageCount,
              coverPath: coverPath,
              importedAt: _clock(),
            ),
      );
    } catch (_) {
      return _FailedBook(
        ImportFailure(file.displayName, 'The book could not be imported.'),
      );
    } finally {
      await storage.discard(staged);
    }
  }

  void _emit(ImportProgress next) {
    progress.value = next;
  }

  void dispose() {
    progress.dispose();
  }
}

/// Builds a display title from a file name, without its extension.
String titleFromFileName(String fileName) => bookTitleFromFileName(fileName);

/// The metadata extractor used for each format in the running application.
BookMetadataExtractor defaultMetadataExtractor(BookFormat format) {
  return switch (format) {
    BookFormat.pdf => const PdfBookMetadataExtractor(),
    BookFormat.epub => const EpubBookMetadataExtractor(),
  };
}

String? _usableTitle(String? title) {
  final trimmed = title?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

sealed class _FileOutcome {
  const _FileOutcome();
}

class _ImportedBook extends _FileOutcome {
  const _ImportedBook(this.book);

  final LibraryBook book;
}

class _DuplicateBook extends _FileOutcome {
  const _DuplicateBook(this.book);

  final LibraryBook book;
}

class _FailedBook extends _FileOutcome {
  const _FailedBook(this.failure);

  final ImportFailure failure;
}
