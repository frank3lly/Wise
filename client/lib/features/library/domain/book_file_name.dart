import 'book_format.dart';

/// Maximum base-name length kept when suggesting a file name.
const int maxBookFileBaseNameLength = 180;

final RegExp _invalidBookFileCharacters = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
final RegExp _whitespace = RegExp(r'\s+');
final RegExp _trailingDotsAndSpaces = RegExp(r'[ .]+$');
final RegExp _windowsReservedName = RegExp(
  r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
  caseSensitive: false,
);

/// Turns a book title or user text into a safe file base name.
///
/// The returned value never includes an extension. It is used to pre-fill the
/// rename field and to keep metadata titles valid on Windows and Android.
String suggestedBookFileBaseName(String title, BookFormat format) {
  var value = title.trim();
  final lower = value.toLowerCase();
  for (final candidate in BookFormat.values) {
    final suffix = '.${candidate.extension}';
    if (lower.endsWith(suffix)) {
      value = value.substring(0, value.length - suffix.length);
      break;
    }
  }
  value = value
      .replaceAll(_invalidBookFileCharacters, ' ')
      .replaceAll(_whitespace, ' ')
      .trim()
      .replaceAll(_trailingDotsAndSpaces, '');
  if (value.length > maxBookFileBaseNameLength) {
    value = value
        .substring(0, maxBookFileBaseNameLength)
        .replaceAll(_trailingDotsAndSpaces, '');
  }
  if (value.isEmpty || value == '.' || value == '..') {
    return '${format.extension}_book';
  }
  if (_windowsReservedName.hasMatch(value.split('.').first)) {
    value = '${value}_book';
  }
  return value;
}

/// Removes a matching book extension typed into the rename field.
String normalizeBookFileBaseName(String input, BookFormat format) {
  var value = input.trim();
  final suffix = '.${format.extension}';
  if (value.toLowerCase().endsWith(suffix)) {
    value = value.substring(0, value.length - suffix.length).trim();
  }
  return value;
}

/// Returns a user-facing validation message, or null when [input] is usable.
String? validateBookFileBaseName(String input, BookFormat format) {
  final value = normalizeBookFileBaseName(input, format);
  if (value.isEmpty) return 'Enter a file name.';
  if (value == '.' || value == '..') return 'Enter a valid file name.';
  if (value.contains('/') || value.contains('\\')) {
    return 'File names cannot contain slashes.';
  }
  if (_invalidBookFileCharacters.hasMatch(value)) {
    return 'File names cannot contain < > : " | ? *.';
  }
  if (value.endsWith(' ') || value.endsWith('.')) {
    return 'File names cannot end with a space or dot.';
  }
  if (_windowsReservedName.hasMatch(value.split('.').first)) {
    return 'That file name is reserved.';
  }
  if (value.length > maxBookFileBaseNameLength) {
    return 'Use at most $maxBookFileBaseNameLength characters.';
  }
  return null;
}
