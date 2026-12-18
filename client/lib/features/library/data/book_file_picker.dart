import 'package:file_picker/file_picker.dart';

import '../domain/book_format.dart';

/// A file selected by the picker, before it has been copied anywhere.
///
/// The file may only be readable through [openRead] on Android, so callers
/// must not depend on a local path.
class PickedBookFile {
  const PickedBookFile({
    required this.displayName,
    required this.format,
    required this.openRead,
  });

  /// The name shown by the picker, including its extension.
  final String displayName;

  final BookFormat format;

  /// Opens a fresh byte stream for the selected file.
  final Stream<List<int>> Function() openRead;
}

/// Selects book files from the device.
abstract interface class BookFilePicker {
  /// Returns an empty list when the user cancels.
  Future<List<PickedBookFile>> pickBooks();
}

/// The native picker used on Android and Windows.
class NativeBookFilePicker implements BookFilePicker {
  const NativeBookFilePicker();

  @override
  Future<List<PickedBookFile>> pickBooks() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import books',
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'epub'],
    );

    final picked = <PickedBookFile>[];
    for (final file in files) {
      final format = BookFormat.fromFileName(file.name);
      if (format == null) continue;
      picked.add(
        PickedBookFile(
          displayName: file.name,
          format: format,
          openRead: file.readAsByteStream,
        ),
      );
    }
    return picked;
  }
}
