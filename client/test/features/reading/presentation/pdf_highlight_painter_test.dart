import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/design/tokens.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/presentation/widgets/pdf_highlight_painter.dart';

void main() {
  Highlight highlight({
    required String id,
    required int page,
    required HighlightColor color,
    required List<NormalizedRect> rects,
  }) {
    return Highlight(
      id: id,
      bookId: 'book',
      locator: PdfLocator(
        page: page,
        offsetX: 0.1,
        offsetY: 0.1,
        zoom: 1,
        rects: rects,
      ),
      sortIndex: page,
      color: color,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
  }

  test('resolves stored normalized rectangles into page paint positions', () {
    final highlights = [
      highlight(
        id: 'h1',
        page: 2,
        color: HighlightColor.yellow,
        rects: [
          NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.05),
          NormalizedRect(x: 0.1, y: 0.3, width: 0.4, height: 0.05),
        ],
      ),
      highlight(
        id: 'h2',
        page: 3,
        color: HighlightColor.blue,
        rects: [NormalizedRect(x: 0.2, y: 0.2, width: 0.2, height: 0.1)],
      ),
    ];
    final painter = PdfHighlightPainter(highlights);
    final pageRect = const Rect.fromLTWH(10, 20, 200, 400);

    final ops = painter.operationsForPage(2, pageRect);
    expect(ops, hasLength(2));
    expect(ops.first.highlightId, 'h1');
    expect(ops.first.rect.left, closeTo(30, 1e-9));
    expect(ops.first.rect.top, closeTo(100, 1e-9));
    expect(ops.first.rect.width, closeTo(100, 1e-9));
    expect(ops.first.rect.height, closeTo(20, 1e-9));
    expect(ops.first.color.r, closeTo(AppColors.highlightYellow.r, 1e-9));
    expect(ops.first.color.a, closeTo(0.38, 1e-2));

    expect(painter.operationsForPage(3, pageRect).single.highlightId, 'h2');
    expect(painter.operationsForPage(9, pageRect), isEmpty);
  });

  test('ignores rectangles on missing pages or empty page rects', () {
    final h = highlight(
      id: 'h1',
      page: 99,
      color: HighlightColor.green,
      rects: [NormalizedRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2)],
    );
    final painter = PdfHighlightPainter([h]);
    expect(
      painter.operationsForPage(1, const Rect.fromLTWH(0, 0, 100, 100)),
      isEmpty,
    );
    expect(painter.operationsForPage(99, Rect.zero), isEmpty);
  });

  test('hit testing finds a highlight under a normalized page point', () {
    final h = highlight(
      id: 'h1',
      page: 2,
      color: HighlightColor.pink,
      rects: [NormalizedRect(x: 0.2, y: 0.3, width: 0.4, height: 0.1)],
    );
    expect(
      highlightAtNormalizedPoint(
        highlights: [h],
        pageNumber: 2,
        x: 0.3,
        y: 0.35,
      ),
      same(h),
    );
    expect(
      highlightAtNormalizedPoint(
        highlights: [h],
        pageNumber: 2,
        x: 0.7,
        y: 0.35,
      ),
      isNull,
    );
    expect(
      highlightAtNormalizedPoint(
        highlights: [h],
        pageNumber: 3,
        x: 0.3,
        y: 0.35,
      ),
      isNull,
    );
  });
}
