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

  group('EpubLocator JSON', () {
    test('round-trips a progress locator without a range', () {
      final locator = EpubLocator(
        cfi: 'epubcfi(/6/4[chap01]!/4/2/1:0)',
        chapterIndex: 2,
        scrollOffset: 0,
      );

      final encoded = locator.toJson();
      expect(encoded, {
        'kind': 'epub',
        'cfi': 'epubcfi(/6/4[chap01]!/4/2/1:0)',
        'chapter_index': 2,
        'scroll_offset': 0.0,
      });
      expect(encoded.containsKey('cfi_range'), isFalse);

      final decoded = ReadingLocator.decode(locator.encode());
      expect(decoded, isA<EpubLocator>());
      expect(decoded, locator);
      expect(decoded.kind, 'epub');
      expect(decoded.sortIndex, 2);
    });

    test('round-trips a highlight locator with a CFI range', () {
      final locator = EpubLocator(
        cfi: 'epubcfi(/6/4[chap01]!/4/2/1:0)',
        cfiRange: 'epubcfi(/6/4[chap01]!/4/2/1,/1:0,/1:12)',
        chapterIndex: 1,
        scrollOffset: 12.5,
      );

      final encoded = locator.toJson();
      expect(encoded['cfi_range'], startsWith('epubcfi('));
      final decoded = ReadingLocator.decode(locator.encode()) as EpubLocator;
      expect(decoded, locator);
      expect(decoded.cfiRange, locator.cfiRange);
      expect(decoded.scrollOffset, 12.5);
    });

    test('decodes a missing or null cfi_range as null', () {
      final missing = ReadingLocator.decode(
        '{"kind":"epub","cfi":"epubcfi(/6/2!/4/2)","chapter_index":0,'
        '"scroll_offset":0}',
      ) as EpubLocator;
      expect(missing.cfiRange, isNull);
      expect(missing.toJson().containsKey('cfi_range'), isFalse);

      final explicitNull = ReadingLocator.decode(
        '{"kind":"epub","cfi":"epubcfi(/6/2!/4/2)","cfi_range":null,'
        '"chapter_index":0,"scroll_offset":0}',
      ) as EpubLocator;
      expect(explicitNull.cfiRange, isNull);
    });

    test('copyWith updates fields and equality matches values', () {
      final locator = EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: 0);
      final changed = locator.copyWith(
        cfiRange: 'epubcfi(/6/2!/4/2,/1:0,/1:4)',
        chapterIndex: 3,
        scrollOffset: 4,
      );
      expect(changed.cfi, locator.cfi);
      expect(changed.cfiRange, isNotNull);
      expect(changed.chapterIndex, 3);
      expect(changed.scrollOffset, 4);
      expect(changed == locator, isFalse);
      expect(changed == changed.copyWith(), isTrue);
      expect(changed.hashCode, changed.copyWith().hashCode);
      expect(locator.copyWith(clearCfiRange: true).cfiRange, isNull);
      expect(changed.toString(), contains('EpubLocator'));
    });

    test('rejects invalid, empty and missing CFI strings', () {
      for (final cfi in ['', 'not-a-cfi', 'epubcfi(', 'epubcfi()', ' pdf']) {
        expect(
          () => EpubLocator(cfi: cfi, chapterIndex: 0),
          throwsFormatException,
        );
      }
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'chapter_index': 0,
          'scroll_offset': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'cfi_range': 'bad-range',
          'chapter_index': 0,
          'scroll_offset': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'cfi_range': '',
          'chapter_index': 0,
          'scroll_offset': 0,
        }),
        throwsFormatException,
      );
    });

    test('rejects invalid chapter index and scroll offset', () {
      expect(
        () => EpubLocator(cfi: 'epubcfi(/6/2!/4/2)', chapterIndex: -1),
        throwsFormatException,
      );
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'chapter_index': 1.5,
          'scroll_offset': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'chapter_index': 0,
        }),
        throwsFormatException,
      );
      for (final offset in [-0.1, double.nan, double.infinity]) {
        expect(
          () => EpubLocator(
            cfi: 'epubcfi(/6/2!/4/2)',
            chapterIndex: 0,
            scrollOffset: offset,
          ),
          throwsFormatException,
        );
      }
      expect(
        () => EpubLocator.fromJson({
          'kind': 'epub',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'chapter_index': 0,
          'scroll_offset': -1,
        }),
        throwsFormatException,
      );
    });

    test('rejects unknown locator kinds', () {
      expect(
        () => ReadingLocator.fromJson({
          'kind': 'mobi',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'chapter_index': 0,
          'scroll_offset': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => ReadingLocator.fromJson({'kind': 'epub'}),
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
