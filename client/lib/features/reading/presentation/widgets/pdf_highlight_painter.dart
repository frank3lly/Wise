import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../domain/highlight.dart';
import '../highlight_colors.dart';
import '../../domain/reading_locator.dart';

/// One highlight rectangle ready to paint on a page.
class HighlightPaintOperation {
  const HighlightPaintOperation({
    required this.highlightId,
    required this.rect,
    required this.color,
  });

  final String highlightId;
  final Rect rect;
  final Color color;
}

/// Paints stored highlight rectangles over rendered PDF pages.
class PdfHighlightPainter {
  PdfHighlightPainter(Iterable<Highlight> highlights)
    : _highlights = List.unmodifiable(highlights);

  final List<Highlight> _highlights;

  /// Resolves the stored normalized rectangles for one page into paint
  /// operations in the page rectangle supplied by the viewer painter.
  List<HighlightPaintOperation> operationsForPage(
    int pageNumber,
    Rect pageRect,
  ) {
    if (pageRect.width <= 0 || pageRect.height <= 0) return const [];
    final operations = <HighlightPaintOperation>[];
    for (final highlight in _highlights) {
      final locator = highlight.locator;
      if (locator is! PdfLocator || locator.page != pageNumber) continue;
      final color = highlightColorFor(highlight.color);
      for (final normalized in locator.rects) {
        final rect = Rect.fromLTWH(
          pageRect.left + normalized.x * pageRect.width,
          pageRect.top + normalized.y * pageRect.height,
          normalized.width * pageRect.width,
          normalized.height * pageRect.height,
        );
        if (rect.width <= 0 || rect.height <= 0) continue;
        operations.add(
          HighlightPaintOperation(
            highlightId: highlight.id,
            rect: rect,
            color: color,
          ),
        );
      }
    }
    return operations;
  }

  void paint(ui.Canvas canvas, Rect pageRect, PdfPage page) {
    for (final operation in operationsForPage(page.pageNumber, pageRect)) {
      canvas.drawRect(
        operation.rect,
        Paint()
          ..color = operation.color
          ..blendMode = BlendMode.multiply,
      );
    }
  }
}

/// Finds the topmost active highlight under a normalized page point.
Highlight? highlightAtNormalizedPoint({
  required List<Highlight> highlights,
  required int pageNumber,
  required double x,
  required double y,
}) {
  for (final highlight in highlights) {
    final locator = highlight.locator;
    if (locator is! PdfLocator || locator.page != pageNumber) continue;
    for (final rect in locator.rects) {
      if (x >= rect.x && x <= rect.right && y >= rect.y && y <= rect.bottom) {
        return highlight;
      }
    }
  }
  return null;
}
