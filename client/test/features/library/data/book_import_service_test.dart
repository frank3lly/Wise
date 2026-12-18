import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_file_picker.dart';
import 'package:wise/features/library/data/book_import_service.dart';
import 'package:wise/features/library/data/book_metadata.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';

import '../../../helpers/fake_book_metadata_extractor.dart';
import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;
  late FakeBookFilePicker picker;
  late BookImportService service;
  late FakeBookMetadataExtractor metadataExtractor;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_import_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    picker = FakeBookFilePicker();
    metadataExtractor = FakeBookMetadataExtractor();
    service = BookImportService(
      picker: picker,
      storage: storage,
      repository: repository,
      metadataExtractor: (_) => metadataExtractor,
      clock: clock.call,
    );
  });

  tearDown(() async {
    service.dispose();
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('imports a PDF with its hash, size and relative path', () async {
    final bytes = utf8.encode('%PDF-1.4');
    final file = await _sourceFile(root, 'Wise_sample.pdf', bytes);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    final report = await service.pickAndImport();

    expect(picker.calls, 1);
    expect(report.failures, isEmpty);
    expect(report.duplicates, isEmpty);
    expect(report.imported, hasLength(1));

    final imported = report.imported.single;
    expect(imported.title, 'Wise sample');
    expect(imported.format, BookFormat.pdf);
    expect(imported.status, ReadingStatus.toRead);
    expect(imported.authors, isEmpty);

    final details = await repository.getBook(imported.id);
    expect(details, isNotNull);
    expect(details!.fileHash, sha256.convert(bytes).toString());
    expect(
      details.fileHash,
      'e16fa5d9b51928755db85b917f0297babaf22c7a47e97d9212adab56e61ba04e',
    );
    expect(details.fileSize, bytes.length);
    expect(details.filePath, isNot(p.isAbsolute(details.filePath)));
    expect(details.filePath, endsWith('.pdf'));

    final stored = storage.resolve(details.filePath);
    expect(await stored.exists(), isTrue);
    expect(p.isWithin(root.path, stored.path), isTrue);
    expect(await stored.length(), bytes.length);
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('imports an EPUB with its own extension and hash', () async {
    final bytes = <int>[0x50, 0x4b, 0x03, 0x04, 0x14, 0x00];
    final file = await _sourceFile(root, 'reflowable_book.epub', bytes);
    picker.files = [pickedFile(file, BookFormat.epub)];

    final report = await service.pickAndImport();
    final details = await repository.getBook(report.imported.single.id);

    expect(details!.format, BookFormat.epub);
    expect(
      details.fileHash,
      'd38f1f4a152ceb94d7366fb851bd64d0c557cd57a0486e57bfb5926a910d5111',
    );
    expect(details.filePath, endsWith('${details.fileHash}.epub'));
    expect(details.title, 'reflowable book');
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('importing the same bytes twice reports a duplicate', () async {
    final bytes = utf8.encode('%PDF-1.4 duplicate');
    final file = await _sourceFile(root, 'Duplicate.pdf', bytes);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    final first = await service.pickAndImport();
    final second = await service.pickAndImport();

    expect(first.imported, hasLength(1));
    expect(second.imported, isEmpty);
    expect(second.duplicates, hasLength(1));
    expect(second.duplicates.single.id, first.imported.single.id);
    expect(second.failures, isEmpty);

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(1));
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('a new book can be imported after the first was soft deleted', () async {
    final bytes = utf8.encode('%PDF-1.4 deleted');
    final file = await _sourceFile(root, 'Deleted.pdf', bytes);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    final first = await service.pickAndImport();
    await repository.softDelete(first.imported.single.id);
    final second = await service.pickAndImport();

    expect(second.imported, hasLength(1));
    expect(second.duplicates, isEmpty);
    expect(second.imported.single.id, isNot(first.imported.single.id));

    final rows = await database.select(database.books).get();
    expect(rows, hasLength(2));
    expect(rows.where((row) => row.deletedAt == null), hasLength(1));
  });

  test('rejects a file whose extension is not PDF or EPUB', () async {
    final file = await _sourceFile(root, 'song.mp3', [1, 2, 3]);
    picker.files = [
      PickedBookFile(
        displayName: 'song.mp3',
        format: BookFormat.pdf,
        openRead: file.openRead,
      ),
    ];

    final report = await service.pickAndImport();

    expect(report.failures, hasLength(1));
    expect(report.failures.single.message, contains('Only PDF and EPUB'));
    expect(await database.select(database.books).get(), isEmpty);
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('a picker cancel does nothing', () async {
    picker.files = [];

    final report = await service.pickAndImport();

    expect(report.isEmpty, isTrue);
    expect(picker.calls, 1);
    expect(service.progress.value.isBusy, isFalse);
    expect(await database.select(database.books).get(), isEmpty);
  });

  test('a read failure is reported and leaves no temporary file', () async {
    picker.files = [
      PickedBookFile(
        displayName: 'Broken.pdf',
        format: BookFormat.pdf,
        openRead: () => Stream.error(const FileSystemException('unreadable')),
      ),
    ];

    final report = await service.pickAndImport();

    expect(report.failures, hasLength(1));
    expect(report.failures.single.displayName, 'Broken.pdf');
    expect(report.failures.single.message, contains('could not be read'));
    expect(await database.select(database.books).get(), isEmpty);
    if (await storage.importsDirectory.exists()) {
      expect(await _isEmpty(storage.importsDirectory), isTrue);
    }
  });

  test('a database failure removes the promoted file', () async {
    final bytes = utf8.encode('%PDF-1.4 failure');
    final file = await _sourceFile(root, 'Failure.pdf', bytes);
    picker.files = [pickedFile(file, BookFormat.pdf)];
    final failing = BookImportService(
      picker: picker,
      storage: storage,
      repository: FailingBookRepository(database),
      metadataExtractor: (_) => metadataExtractor,
      clock: clock.call,
    );
    addTearDown(failing.dispose);

    final report = await failing.pickAndImport();

    expect(report.failures, hasLength(1));
    expect(report.failures.single.message, contains('could not be saved'));
    expect(await database.select(database.books).get(), isEmpty);
    expect(await _isEmpty(storage.booksDirectory), isTrue);
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('progress reports picking, copying and saving', () async {
    final file = await _sourceFile(root, 'Progress.pdf', [1, 2, 3]);
    picker.files = [pickedFile(file, BookFormat.pdf)];
    final stages = <ImportStage>[];
    final subscription = service.progressStream.listen(
      (progress) => stages.add(progress.stage),
    );
    addTearDown(subscription.cancel);

    await service.pickAndImport();
    await Future<void>.delayed(Duration.zero);

    expect(stages, contains(ImportStage.picking));
    expect(stages, contains(ImportStage.copying));
    expect(stages, contains(ImportStage.saving));
    expect(stages.last, ImportStage.idle);
  });

  test('uses extracted metadata and stores a cover', () async {
    metadataExtractor.metadata = ExtractedBookMetadata(
      title: 'Extracted title',
      subtitle: 'Extracted subtitle',
      description: 'Extracted description',
      authorNames: ['Ada Lovelace', 'Grace Hopper'],
      pageCount: 42,
      coverBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      coverMimeType: 'image/jpeg',
    );
    final file = await _sourceFile(root, 'fallback.pdf', [1, 2, 3]);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    final report = await service.pickAndImport();
    final details = await repository.getBook(report.imported.single.id);

    expect(details!.title, 'Extracted title');
    expect(details.subtitle, 'Extracted subtitle');
    expect(details.description, 'Extracted description');
    expect(details.pageCount, 42);
    expect(details.authorLine, 'Ada Lovelace, Grace Hopper');
    expect(details.coverPath, isNotNull);
    expect(details.coverPath, endsWith('.jpg'));
    expect(await storage.resolve(details.coverPath!).exists(), isTrue);
    expect(await database.select(database.authors).get(), hasLength(2));
    expect(metadataExtractor.calls, 1);
  });

  test('reuses author rows across extracted imports', () async {
    metadataExtractor.metadata = const ExtractedBookMetadata(
      title: 'First',
      authorNames: ['Ada Lovelace', 'Grace Hopper'],
    );
    picker.files = [
      pickedFile(await _sourceFile(root, 'first.pdf', [1]), BookFormat.pdf),
    ];
    await service.pickAndImport();

    metadataExtractor.metadata = const ExtractedBookMetadata(
      title: 'Second',
      authorNames: [' grace hopper ', 'Ada Lovelace'],
    );
    picker.files = [
      pickedFile(await _sourceFile(root, 'second.pdf', [2]), BookFormat.pdf),
    ];
    final report = await service.pickAndImport();

    final details = await repository.getBook(report.imported.single.id);
    expect(details!.authorLine, 'Grace Hopper, Ada Lovelace');
    expect(await database.select(database.authors).get(), hasLength(2));
  });

  test('a book without a cover still imports with an empty cover path', () async {
    metadataExtractor.metadata = const ExtractedBookMetadata(
      title: 'No cover',
    );
    final file = await _sourceFile(root, 'no-cover.pdf', [1, 2]);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    final report = await service.pickAndImport();

    final details = await repository.getBook(report.imported.single.id);
    expect(details!.coverPath, isNull);
  });

  test('a duplicate import does not extract metadata twice', () async {
    metadataExtractor.metadata = const ExtractedBookMetadata(title: 'Once');
    final file = await _sourceFile(root, 'once.pdf', [4, 5, 6]);
    picker.files = [pickedFile(file, BookFormat.pdf)];

    await service.pickAndImport();
    final duplicateReport = await service.pickAndImport();

    expect(metadataExtractor.calls, 1);
    expect(duplicateReport.duplicates, hasLength(1));
  });

  test('a metadata failure removes the promoted file', () async {
    final file = await _sourceFile(root, 'unreadable.pdf', [7, 8, 9]);
    picker.files = [pickedFile(file, BookFormat.pdf)];
    final failing = BookImportService(
      picker: picker,
      storage: storage,
      repository: repository,
      metadataExtractor: (_) => FailingMetadataExtractor(),
      clock: clock.call,
    );
    addTearDown(failing.dispose);

    final report = await failing.pickAndImport();

    expect(report.failures, hasLength(1));
    expect(report.failures.single.message, contains('could not be parsed'));
    expect(await database.select(database.books).get(), isEmpty);
    expect(await _isEmpty(storage.booksDirectory), isTrue);
    expect(await _isEmpty(storage.importsDirectory), isTrue);
  });

  test('a cover save failure keeps the book without a cover', () async {
    metadataExtractor.metadata = ExtractedBookMetadata(
      title: 'Coverless',
      coverBytes: Uint8List.fromList([0xFF, 0xD8]),
      coverMimeType: 'image/jpeg',
    );
    final file = await _sourceFile(root, 'coverless.pdf', [10]);
    picker.files = [pickedFile(file, BookFormat.pdf)];
    final failingStorage = FailingCoverStorage(root);
    final failing = BookImportService(
      picker: picker,
      storage: failingStorage,
      repository: repository,
      metadataExtractor: (_) => metadataExtractor,
      clock: clock.call,
    );
    addTearDown(failing.dispose);

    final report = await failing.pickAndImport();

    expect(report.imported, hasLength(1));
    expect(report.failures, isEmpty);
    final details = await repository.getBook(report.imported.single.id);
    expect(details!.coverPath, isNull);
  });

  test('titles are derived from the file name', () {
    expect(titleFromFileName('A_quiet-title.pdf'), 'A quiet title');
    expect(titleFromFileName('  spaced  --  name .epub'), 'spaced name');
    expect(titleFromFileName('.pdf'), 'Untitled');
    expect(titleFromFileName('---.pdf'), 'Untitled');
  });
}

PickedBookFile pickedFile(File file, BookFormat format) {
  return PickedBookFile(
    displayName: p.basename(file.path),
    format: format,
    openRead: file.openRead,
  );
}

Future<File> _sourceFile(
  Directory root,
  String name,
  List<int> bytes,
) async {
  final directory = Directory(p.join(root.path, 'source'));
  await directory.create(recursive: true);
  final file = File(p.join(directory.path, name));
  await file.writeAsBytes(bytes);
  return file;
}

Future<bool> _isEmpty(Directory directory) async {
  if (!await directory.exists()) return true;
  return (await directory.list().toList()).isEmpty;
}

class FakeBookFilePicker implements BookFilePicker {
  List<PickedBookFile> files = [];
  int calls = 0;

  @override
  Future<List<PickedBookFile>> pickBooks() async {
    calls++;
    return files;
  }
}

class FailingBookRepository extends BookRepository {
  FailingBookRepository(super.e);

  @override
  Future<void> insertImportedBook({
    required String id,
    required String title,
    required BookFormat format,
    required String fileHash,
    required int fileSize,
    required String filePath,
    String? subtitle,
    String? description,
    String? coverPath,
    int? pageCount,
    int? wordCount,
    List<String> authors = const [],
    ReadingStatus status = ReadingStatus.toRead,
  }) async {
    throw StateError('database write failed');
  }
}

class FailingMetadataExtractor implements BookMetadataExtractor {
  @override
  Future<ExtractedBookMetadata> extract({
    required String filePath,
    required BookFormat format,
  }) async {
    throw const BookMetadataException('The book could not be parsed.');
  }
}

class FailingCoverStorage extends BookStorage {
  FailingCoverStorage(super.root);

  @override
  Future<String> saveCover({
    required String bookId,
    required Uint8List bytes,
    required String extension,
  }) async {
    throw const FileSystemException('cover write failed');
  }
}
