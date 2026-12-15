import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

void main() {
  group('PdfLocator JSON', () {
    test('round-trips a progress locator without rects', () {
      final locator = PdfLocator(
        page: 3,
        offsetX: 0.25,
        offsetY: 0.75,
        zoom: 1.5,
      );

      final encoded = locator.toJson();
      expect(encoded, {
        'kind': 'pdf',
        'page': 3,
        'offset_x': 0.25,
        'offset_y': 0.75,
        'zoom': 1.5,
      });
      expect(encoded.containsKey('rects'), isFalse);

      final decoded = ReadingLocator.decode(locator.encode());
      expect(decoded, isA<PdfLocator>());
      expect(decoded, locator);
      expect(decoded.kind, 'pdf');
      expect(decoded.sortIndex, 3);
    });

    test('round-trips a highlight locator with several rects', () {
      final locator = PdfLocator(
        page: 7,
        offsetX: 0.1,
        offsetY: 0.2,
        zoom: 2,
        rects: [
          NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.04),
          NormalizedRect(x: 0.1, y: 0.25, width: 0.4, height: 0.04),
        ],
      );

      final decoded = ReadingLocator.decode(locator.encode());
      expect(decoded, locator);
      final pdf = decoded as PdfLocator;
      expect(pdf.rects, hasLength(2));
      expect(pdf.rects.first.x, 0.1);
      expect(pdf.rects.last.height, 0.04);
    });

    test('decodes missing rects as empty and omits empty rects', () {
      final decoded = ReadingLocator.decode(
        '{"kind":"pdf","page":2,"offset_x":0.4,"offset_y":0.6,"zoom":1}',
      ) as PdfLocator;
      expect(decoded.rects, isEmpty);
      expect(decoded.toJson().containsKey('rects'), isFalse);

      final empty = ReadingLocator.decode(
        '{"kind":"pdf","page":2,"offset_x":0.4,"offset_y":0.6,"zoom":1,'
        '"rects":[]}',
      ) as PdfLocator;
      expect(empty.rects, isEmpty);
      expect(empty.toJson().containsKey('rects'), isFalse);
    });

    test('rejects invalid page, zoom, kind and malformed JSON', () {
      expect(
        () => PdfLocator.fromJson({
          'kind': 'pdf',
          'page': 0,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': 1,
        }),
        throwsFormatException,
      );
      expect(
        () => PdfLocator.fromJson({
          'kind': 'pdf',
          'page': 1,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => PdfLocator.fromJson({
          'kind': 'pdf',
          'page': 1,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': double.nan,
        }),
        throwsFormatException,
      );
      expect(
        () => ReadingLocator.fromJson({
          'kind': 'epub',
          'page': 1,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': 1,
        }),
        throwsFormatException,
      );
      expect(() => ReadingLocator.decode('not json'), throwsFormatException);
      expect(() => ReadingLocator.decode('[]'), throwsFormatException);
    });

    test('rejects invalid rectangle bounds', () {
      expect(
        () => NormalizedRect.fromJson({
          'x': 0.8,
          'y': 0.1,
          'width': 0.5,
          'height': 0.1,
        }),
        throwsFormatException,
      );
      expect(
        () => NormalizedRect.fromJson({
          'x': -0.1,
          'y': 0.1,
          'width': 0.5,
          'height': 0.1,
        }),
        throwsFormatException,
      );
      expect(
        () => NormalizedRect.fromJson({
          'x': 0.1,
          'y': 0.1,
          'width': 0,
          'height': 0.1,
        }),
        throwsFormatException,
      );
      expect(
        () => NormalizedRect.fromJson({
          'x': 0.1,
          'y': 0.1,
          'width': double.infinity,
          'height': 0.1,
        }),
        throwsFormatException,
      );
      expect(
        () => PdfLocator.fromJson({
          'kind': 'pdf',
          'page': 1,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': 1,
          'rects': [
            {'x': 0.1, 'y': 0.1, 'width': 0.2, 'height': 0.2},
          ],
        }),
        returnsNormally,
      );
      expect(
        () => PdfLocator.fromJson({
          'kind': 'pdf',
          'page': 1,
          'offset_x': 0,
          'offset_y': 0,
          'zoom': 1,
          'rects': 'not a list',
        }),
        throwsFormatException,
      );
    });
  });

  group('NormalizedRect', () {
    test('clamps values to the page', () {
      final rect = NormalizedRect(x: -0.5, y: 1.2, width: 2, height: 2);
      expect(rect.x, 0);
      expect(rect.y, 1);
      expect(rect.width, 1);
      expect(rect.height, 0);
      expect(rect.right, lessThanOrEqualTo(1));
      expect(rect.bottom, lessThanOrEqualTo(1));
    });

    test('clamps rects that extend past the page edge', () {
      final rect = NormalizedRect(x: 0.75, y: 0.8, width: 0.5, height: 0.5);
      expect(rect.x, 0.75);
      expect(rect.width, closeTo(0.25, 1e-9));
      expect(rect.y, 0.8);
      expect(rect.height, closeTo(0.2, 1e-9));
    });

    test('rejects non-finite values', () {
      expect(
        () => NormalizedRect(x: double.nan, y: 0, width: 0.5, height: 0.5),
        throwsFormatException,
      );
    });
  });

  test('PdfLocator clamps normalized offsets', () {
    final locator = PdfLocator(page: 1, offsetX: 2, offsetY: -1, zoom: 1);
    expect(locator.offsetX, 1);
    expect(locator.offsetY, 0);
  });
}
