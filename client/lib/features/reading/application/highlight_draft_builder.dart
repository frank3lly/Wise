import '../domain/highlight.dart';
import '../domain/reader_selection.dart';
import '../domain/reading_locator.dart';

/// Converts a reader selection into one highlight draft per valid page range.
///
/// Ranges without text or normalized rectangles are ignored. The bounding
/// top-left of the rectangles becomes the locator offset.
List<HighlightDraft> highlightDraftsFromSelection({
  required ReaderSelection selection,
  required HighlightColor color,
  String? note,
  double? zoom,
}) {
  final drafts = <HighlightDraft>[];
  for (final range in selection.ranges) {
    final locator = range.locator;
    final text = range.text.trim();
    if (locator is! PdfLocator || locator.rects.isEmpty || text.isEmpty) {
      continue;
    }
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
  }
  return drafts;
}
