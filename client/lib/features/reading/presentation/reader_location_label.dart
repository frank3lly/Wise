import '../domain/reading_locator.dart';

/// Location label used by the shared bookmark and highlight panels.
String readerLocationLabel(ReadingLocator locator) {
  return switch (locator) {
    PdfLocator() => 'Page ${locator.page}',
    EpubLocator() => 'Chapter ${locator.chapterIndex + 1}',
  };
}

/// Label for an annotation, preferring an explicit bookmark label.
String readerAnnotationLabel({
  required ReadingLocator locator,
  String? explicitLabel,
}) {
  final trimmed = explicitLabel?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  return readerLocationLabel(locator);
}
