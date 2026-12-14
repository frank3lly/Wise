import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'book_file_picker.dart';
import 'book_import_service.dart';
import 'book_repository.dart';
import 'book_storage.dart';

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

/// The live import progress, or idle while the service is being prepared.
final importProgressProvider = StreamProvider<ImportProgress>((ref) {
  final service = ref.watch(bookImportServiceProvider).asData?.value;
  if (service == null) return Stream.value(const ImportProgress.idle());
  return service.progressStream;
});
