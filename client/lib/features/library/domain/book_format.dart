/// The file formats the library accepts.
enum BookFormat {
  pdf('pdf', 'PDF'),
  epub('epub', 'EPUB');

  const BookFormat(this.wireValue, this.label);

  /// The value stored in the database and sent over the API.
  final String wireValue;

  /// The short name used by the interface.
  final String label;

  String get extension => wireValue;

  static BookFormat? fromWire(String value) {
    for (final format in values) {
      if (format.wireValue == value) return format;
    }
    return null;
  }

  static BookFormat? fromExtension(String extension) {
    return fromWire(extension.toLowerCase());
  }

  static BookFormat? fromFileName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return null;
    return fromExtension(fileName.substring(dot + 1));
  }
}
