import 'dart:ui';

import '../domain/reading_locator.dart';

/// The normalized top-left of the visible part of a page.
class VisiblePageOffset {
  const VisiblePageOffset({required this.x, required this.y});

  final double x;
  final double y;

  @override
  bool operator ==(Object other) {
    return other is VisiblePageOffset && other.x == x && other.y == y;
  }

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'VisiblePageOffset(x: $x, y: $y)';
}

/// Computes the normalized top-left of the intersection between a page and
/// the visible document area. Both rectangles are in document coordinates.
VisiblePageOffset visiblePageOffset({
  required Rect pageRect,
  required Rect visibleRect,
}) {
  if (pageRect.width <= 0 || pageRect.height <= 0) {
    return const VisiblePageOffset(x: 0, y: 0);
  }
  final visible = pageRect.intersect(visibleRect);
  if (visible.width <= 0 || visible.height <= 0) {
    return const VisiblePageOffset(x: 0, y: 0);
  }
  return VisiblePageOffset(
    x: ((visible.left - pageRect.left) / pageRect.width).clamp(0.0, 1.0),
    y: ((visible.top - pageRect.top) / pageRect.height).clamp(0.0, 1.0),
  );
}

/// The normalized progress for a one-based page.
double progressPercentForPage(int page, int pageCount) {
  if (pageCount <= 0) return 0;
  return (page.clamp(1, pageCount) / pageCount).clamp(0.0, 1.0);
}

/// Clamps a requested zoom to the viewer limits.
double clampZoom(
  double zoom, {
  required double minZoom,
  required double maxZoom,
}) {
  if (!zoom.isFinite || zoom <= 0) {
    return minZoom.isFinite && minZoom > 0 ? minZoom : 1;
  }
  if (!minZoom.isFinite || minZoom <= 0) return zoom;
  if (!maxZoom.isFinite || maxZoom < minZoom) {
    return zoom < minZoom ? minZoom : zoom;
  }
  return zoom.clamp(minZoom, maxZoom);
}

/// The document point that places a normalized page offset at the top-left
/// of the viewport.
Offset documentOffsetForLocator({
  required Rect pageRect,
  required PdfLocator locator,
}) {
  return Offset(
    pageRect.left + locator.offsetX * pageRect.width,
    pageRect.top + locator.offsetY * pageRect.height,
  );
}

/// Normalizes a page-local Flutter rectangle against the painted page size.
/// Empty rectangles are ignored.
List<NormalizedRect> normalizePageRects(
  Iterable<Rect> rects, {
  required Size pageSize,
}) {
  if (pageSize.width <= 0 || pageSize.height <= 0) return const [];
  final normalized = <NormalizedRect>[];
  for (final rect in rects) {
    if (rect.width <= 0 || rect.height <= 0) continue;
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.width.isFinite ||
        !rect.height.isFinite) {
      continue;
    }
    final left = rect.left.clamp(0.0, pageSize.width);
    final top = rect.top.clamp(0.0, pageSize.height);
    final right = rect.right.clamp(left, pageSize.width);
    final bottom = rect.bottom.clamp(top, pageSize.height);
    if (right <= left || bottom <= top) continue;
    normalized.add(
      NormalizedRect(
        x: left / pageSize.width,
        y: top / pageSize.height,
        width: (right - left) / pageSize.width,
        height: (bottom - top) / pageSize.height,
      ),
    );
  }
  return normalized;
}
