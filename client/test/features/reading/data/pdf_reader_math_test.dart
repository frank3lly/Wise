import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wise/features/reading/data/pdf_reader_document_controller.dart';
import 'package:wise/features/reading/data/pdf_reader_math.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

void main() {
  group('visiblePageOffset', () {
    test('normalizes the visible page top-left', () {
      final offset = visiblePageOffset(
        pageRect: const Rect.fromLTWH(10, 20, 100, 200),
        visibleRect: const Rect.fromLTWH(35, 60, 50, 40),
      );
      expect(offset.x, closeTo(0.25, 1e-9));
      expect(offset.y, closeTo(0.2, 1e-9));
    });

    test('clamps when the viewport covers the whole page', () {
      final offset = visiblePageOffset(
        pageRect: const Rect.fromLTWH(10, 20, 100, 200),
        visibleRect: const Rect.fromLTWH(0, 0, 300, 400),
      );
      expect(offset.x, 0);
      expect(offset.y, 0);
    });

    test('returns zero for a non-intersecting or empty page', () {
      expect(
        visiblePageOffset(
          pageRect: const Rect.fromLTWH(10, 20, 100, 200),
          visibleRect: const Rect.fromLTWH(300, 300, 10, 10),
        ),
        const VisiblePageOffset(x: 0, y: 0),
      );
      expect(
        visiblePageOffset(
          pageRect: Rect.zero,
          visibleRect: const Rect.fromLTWH(0, 0, 10, 10),
        ),
        const VisiblePageOffset(x: 0, y: 0),
      );
    });
  });

  test('progressPercentForPage uses one-based pages and clamps', () {
    expect(progressPercentForPage(1, 12), closeTo(1 / 12, 1e-9));
    expect(progressPercentForPage(12, 12), 1);
    expect(progressPercentForPage(99, 12), 1);
    expect(progressPercentForPage(0, 12), closeTo(1 / 12, 1e-9));
    expect(progressPercentForPage(1, 0), 0);
  });

  test('clampZoom honors viewer limits and repairs invalid zoom', () {
    expect(clampZoom(0.5, minZoom: 0.8, maxZoom: 4), 0.8);
    expect(clampZoom(5, minZoom: 0.8, maxZoom: 4), 4);
    expect(clampZoom(1.5, minZoom: 0.8, maxZoom: 4), 1.5);
    expect(clampZoom(double.nan, minZoom: 0.8, maxZoom: 4), 0.8);
    expect(clampZoom(0, minZoom: 0.8, maxZoom: 4), 0.8);
  });

  test('documentOffsetForLocator maps normalized offsets into a page rect', () {
    final pageRect = const Rect.fromLTWH(10, 20, 100, 200);
    final locator = PdfLocator(page: 2, offsetX: 0.25, offsetY: 0.5, zoom: 1.5);
    final offset = documentOffsetForLocator(
      pageRect: pageRect,
      locator: locator,
    );
    expect(offset.dx, closeTo(35, 1e-9));
    expect(offset.dy, closeTo(120, 1e-9));
  });

  test('documentOffsetForLocator works with a rotated page rect', () {
    // A rotated page is laid out with its painted (swapped) dimensions.
    final rotatedRect = const Rect.fromLTWH(0, 0, 792, 612);
    final locator = PdfLocator(page: 3, offsetX: 0.5, offsetY: 0.25, zoom: 1);
    final offset = documentOffsetForLocator(
      pageRect: rotatedRect,
      locator: locator,
    );
    expect(offset.dx, closeTo(396, 1e-9));
    expect(offset.dy, closeTo(153, 1e-9));
  });

  test('normalizePageRects clamps and ignores empty rectangles', () {
    final rects = normalizePageRects(const [
      Rect.fromLTWH(10, 20, 50, 40),
      Rect.fromLTWH(90, 80, 30, 30),
      Rect.fromLTWH(0, 0, 0, 10),
    ], pageSize: const Size(100, 100));
    expect(rects, hasLength(2));
    expect(rects.first.x, closeTo(0.1, 1e-9));
    expect(rects.first.y, closeTo(0.2, 1e-9));
    expect(rects.first.width, closeTo(0.5, 1e-9));
    expect(rects.last.x, closeTo(0.9, 1e-9));
    expect(rects.last.width, closeTo(0.1, 1e-9));
    expect(rects.last.right, lessThanOrEqualTo(1));
  });

  test('PDF fit modes map to pdfrx fit modes', () {
    expect(pdfFitModeFor(PdfReaderFitMode.fitWidth), PdfFitMode.fill);
    expect(pdfFitModeFor(PdfReaderFitMode.fitPage), PdfFitMode.fit);
    expect(pdfFitModeFor(PdfReaderFitMode.actualSize), PdfFitMode.none);
  });
}
