import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wise/features/reading/data/pdf_reader_math.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reader.pdf opens with pages, outline, rotation and text', () async {
    final cache = await Directory.systemTemp.createTemp('wise_pdfrx_reader_');
    addTearDown(() => cache.delete(recursive: true));
    Pdfrx.cacheDirectoryPath = cache.path;
    await pdfrxFlutterInitialize();

    final document = await PdfDocument.openFile(
      File('test/fixtures/reader.pdf').absolute.path,
    );
    addTearDown(document.dispose);

    expect(document.pages, hasLength(12));
    expect(document.pages[0].width, 612);
    expect(document.pages[1].width, 420);
    expect(document.pages[2].rotation, PdfPageRotation.clockwise90);
    expect(document.pages[7].rotation, PdfPageRotation.clockwise270);

    final outline = await document.loadOutline();
    expect(outline, isNotEmpty);
    expect(
      outline.map((entry) => entry.title),
      containsAll(['Part One', 'Part Two']),
    );
    expect(
      outline.first.children.map((entry) => entry.title),
      containsAll(['Chapter 1', 'Chapter 2']),
    );
    expect(outline.first.dest, isNotNull);
    expect(outline.first.children.first.dest, isNotNull);

    final text = await document.pages.first.loadText();
    expect(text?.fullText, contains('Wise Reader Fixture - Page 1'));
    final page4Text = await document.pages[3].loadText();
    expect(page4Text?.fullText, contains('needle'));

    // A rotated page still normalizes text rectangles into the page bounds.
    final rotatedPage = document.pages[2];
    const pageRect = Rect.fromLTWH(0, 0, 792, 612);
    final pageText = await rotatedPage.loadStructuredText();
    expect(pageText, isNotNull);
    final range = PdfPageTextRange(
      pageText: pageText,
      start: 0,
      end: pageText.fullText.length,
    );
    final rects = <Rect>[];
    for (final fragment in range.enumerateFragmentBoundingRects()) {
      rects.add(
        fragment.bounds.toRect(
          page: rotatedPage,
          scaledPageSize: pageRect.size,
        ),
      );
    }
    final normalized = normalizePageRects(rects, pageSize: pageRect.size);
    expect(normalized, isNotEmpty);
    for (final rect in normalized) {
      expect(rect.x, inInclusiveRange(0, 1));
      expect(rect.y, inInclusiveRange(0, 1));
      expect(rect.right, lessThanOrEqualTo(1));
      expect(rect.bottom, lessThanOrEqualTo(1));
    }
  });

  test(
    'reader.pdf text selection rects round-trip through the locator codec',
    () async {
      final cache = await Directory.systemTemp.createTemp('wise_pdfrx_select_');
      addTearDown(() => cache.delete(recursive: true));
      Pdfrx.cacheDirectoryPath = cache.path;
      await pdfrxFlutterInitialize();

      final document = await PdfDocument.openFile(
        File('test/fixtures/reader.pdf').absolute.path,
      );
      addTearDown(document.dispose);

      final page = document.pages[3];
      final pageText = await page.loadStructuredText();
      expect(pageText, isNotNull);
      final start = pageText.fullText.indexOf('needle');
      expect(start, greaterThanOrEqualTo(0));
      final range = PdfPageTextRange(
        pageText: pageText,
        start: start,
        end: start + 'needle'.length,
      );
      const pageRect = Rect.fromLTWH(0, 0, 420, 595);
      final rects = <Rect>[];
      for (final fragment in range.enumerateFragmentBoundingRects()) {
        rects.add(
          fragment.bounds.toRect(page: page, scaledPageSize: pageRect.size),
        );
      }
      final normalized = normalizePageRects(rects, pageSize: pageRect.size);
      expect(normalized, isNotEmpty);
      final locator = PdfLocator(
        page: 4,
        offsetX: normalized.first.x,
        offsetY: normalized.first.y,
        zoom: 1.5,
        rects: normalized,
      );
      final decoded = ReadingLocator.decode(locator.encode());
      expect(decoded, locator);
    },
  );

  test('reader_no_text.pdf has an empty text layer', () async {
    final cache = await Directory.systemTemp.createTemp('wise_pdfrx_notext_');
    addTearDown(() => cache.delete(recursive: true));
    Pdfrx.cacheDirectoryPath = cache.path;
    await pdfrxFlutterInitialize();

    final document = await PdfDocument.openFile(
      File('test/fixtures/reader_no_text.pdf').absolute.path,
    );
    addTearDown(document.dispose);

    expect(document.pages, hasLength(1));
    final text = await document.pages.first.loadText();
    expect(text == null || text.fullText.trim().isEmpty, isTrue);
  });
}
