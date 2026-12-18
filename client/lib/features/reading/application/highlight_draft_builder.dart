import '../domain/highlight.dart';
import '../domain/reader_selection.dart';
import '../domain/reading_locator.dart';

/// Converts a reader selection into one highlight draft per valid page or
/// EPUB range.
///
/// PDF ranges without text or normalized rectangles are ignored. The bounding
/// top-left of the rectangles becomes the locator offset. EPUB ranges without
/// text or a CFI range are ignored and need no rectangles or zoom.
List<HighlightDraft> highlightDraftsFromSelection({
  required ReaderSelection selection,
  required HighlightColor color,
  String? note,
  double? zoom,
}) {
  final drafts = <HighlightDraft>[];
  for (final range in selection.ranges) {
    final text = range.text.trim();
    if (text.isEmpty) continue;

    final locator = range.locator;
    if (locator is PdfLocator) {
      if (locator.rects.isEmpty) continue;
      var minX = double.infinity;
      var minY = double.infinity;
      for (final rect in locator.rects) {
        if (rect.x < minX) minX = rect.x;
        if (rect.y < minY) minY = rect.y;
      }
      final placed = PdfLocator(
        page: locator.page,
        offsetX: minX,
        offsetY: minY,
        zoom: zoom ?? locator.zoom,
        rects: locator.rects,
      );
      drafts.add(
        HighlightDraft(locator: placed, color: color, text: text, note: note),
      );
      continue;
    }

    if (locator is EpubLocator) {
      final cfiRange = locator.cfiRange;
      if (cfiRange == null || cfiRange.trim().isEmpty) continue;
      if (!locator.cfi.startsWith('epubcfi(') ||
          !cfiRange.startsWith('epubcfi(')) {
        continue;
      }
      drafts.add(
        HighlightDraft(locator: locator, color: color, text: text, note: note),
      );
    }
  }
  return drafts;
}
