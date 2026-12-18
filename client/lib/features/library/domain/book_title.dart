/// Builds a display title from a file name, without its extension.
String bookTitleFromFileName(String fileName) {
  final dot = fileName.lastIndexOf('.');
  var stem = dot >= 0 ? fileName.substring(0, dot) : fileName;
  stem = stem
      .replaceAll(RegExp('[_-]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return stem.isEmpty ? 'Untitled' : stem;
}
