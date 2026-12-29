import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'book_file_picker.dart';
import 'book_import_service.dart';
import 'book_repository.dart';
import 'book_storage.dart';
import 'epub_chapter_label_resolver.dart';
import 'incoming_book_service.dart';
import 'library_management_service.dart';
import 'welcome_book_seeder.dart';
import '../domain/book_details.dart';
import '../domain/book_format.dart';
import '../domain/library_book.dart';
import '../domain/library_query.dart';
import '../domain/library_sort.dart';
import '../domain/reading_status.dart';
import '../domain/reading_status_filter.dart';

/// The native file picker. Tests override this provider with a fake.
final bookFilePickerProvider = Provider<BookFilePicker>((ref) {
  return const NativeBookFilePicker();
});

/// The storage root under the application support directory.
final bookStorageProvider = FutureProvider<BookStorage>((ref) async {
  final directory = await getApplicationSupportDirectory();
  return BookStorage(directory);
});

/// The import pipeline, ready once the storage root is known.
final bookImportServiceProvider = FutureProvider<BookImportService>((
  ref,
) async {
  final storage = await ref.watch(bookStorageProvider.future);
  final service = BookImportService(
    picker: ref.watch(bookFilePickerProvider),
    storage: storage,
    repository: ref.watch(bookRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Native share / Open with intake for incoming book files.
final incomingBookServiceProvider = Provider<IncomingBookSource>((ref) {
  final service = IncomingBookService();
  ref.onDispose(service.dispose);
  return service;
});

/// Seeds the bundled Welcome to Wise guide into a fresh library.
final welcomeBookSeederProvider = FutureProvider<WelcomeBookSeeder>((
  ref,
) async {
  final storage = await ref.watch(bookStorageProvider.future);
  return WelcomeBookSeeder(
    storage: storage,
    repository: ref.watch(bookRepositoryProvider),
    loadBytes: () async {
      final data = await rootBundle.load(WelcomeBookSeeder.defaultAssetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    },
  );
});

/// The live import progress, or idle while the service is being prepared.
final importProgressProvider = StreamProvider<ImportProgress>((ref) {
  final service = ref.watch(bookImportServiceProvider).asData?.value;
  if (service == null) return Stream.value(const ImportProgress.idle());
  return service.progressStream;
});

/// The query state of the library shelf.
final libraryQueryProvider =
    NotifierProvider<LibraryQueryNotifier, LibraryQuery>(
      LibraryQueryNotifier.new,
    );

class LibraryQueryNotifier extends Notifier<LibraryQuery> {
  @override
  LibraryQuery build() => const LibraryQuery();

  void setSearch(String search) {
    state = state.copyWith(search: search);
  }

  void setSort(LibrarySort sort) {
    state = state.copyWith(sort: sort);
  }

  void setFilter(ReadingStatusFilter filter) {
    state = state.copyWith(filter: filter);
  }

  void reset() {
    state = const LibraryQuery();
  }
}

/// The filtered and sorted shelf.
final libraryBooksProvider = StreamProvider<List<LibraryBook>>((ref) {
  final query = ref.watch(libraryQueryProvider);
  return ref
      .watch(bookRepositoryProvider)
      .watchLibrary(
        search: query.search,
        sort: query.sort,
        filter: query.filter,
      );
});

/// How many active books carry each reading status.
final statusCountsProvider = StreamProvider<Map<ReadingStatus, int>>((ref) {
  return ref.watch(bookRepositoryProvider).watchStatusCounts();
});

/// The number of active books in the library, or null while loading.
final activeBookCountProvider = Provider<int?>((ref) {
  final counts = ref.watch(statusCountsProvider).asData?.value;
  if (counts == null) return null;
  return counts.values.fold<int>(0, (total, count) => total + count);
});

/// Total bytes of active imported book files, for the local storage summary.
final activeBookBytesProvider = StreamProvider<int>((ref) {
  return ref.watch(bookRepositoryProvider).watchActiveFileBytes();
});

/// The summary of the last completed import, until it is dismissed.
final importReportProvider =
    NotifierProvider<ImportReportNotifier, ImportReport?>(
      ImportReportNotifier.new,
    );

class ImportReportNotifier extends Notifier<ImportReport?> {
  @override
  ImportReport? build() => null;

  void setReport(ImportReport report) {
    state = report;
  }

  void clear() {
    state = null;
  }
}

/// The full record for one active book.
final bookDetailsProvider = FutureProvider.family<BookDetails?, String>((
  ref,
  bookId,
) {
  return ref.watch(bookRepositoryProvider).getBook(bookId);
});

/// Actual TOC chapter labels keyed by EPUB spine index for a book.
final bookChapterLabelsProvider =
    FutureProvider.family<Map<int, String>, String>((ref, bookId) async {
      final details = await ref.watch(bookDetailsProvider(bookId).future);
      if (details == null || details.format != BookFormat.epub) return const {};
      final storage = await ref.watch(bookStorageProvider.future);
      final file = storage.resolve(details.filePath);
      if (!await file.exists()) return const {};
      return const EpubChapterLabelResolver().resolve(file.path);
    });

/// The active book with the latest opened timestamp, if any.
final lastOpenedBookProvider = StreamProvider<LibraryBook?>((ref) {
  return ref.watch(bookRepositoryProvider).watchLastOpenedBook();
});

/// Coordinates tombstone writes and local file removal.
final libraryManagementServiceProvider =
    FutureProvider<LibraryManagementService>((ref) async {
      final storage = await ref.watch(bookStorageProvider.future);
      return LibraryManagementService(
        repository: ref.watch(bookRepositoryProvider),
        storage: storage,
      );
    });
