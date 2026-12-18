import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/presentation/reader_location_label.dart';

void main() {
  test('labels PDF locators by one-based page', () {
    final locator = PdfLocator(page: 7, offsetX: 0, offsetY: 0, zoom: 1);
    expect(readerLocationLabel(locator), 'Page 7');
    expect(readerAnnotationLabel(locator: locator), 'Page 7');
  });

  test('labels EPUB locators by one-based chapter', () {
    final locator = EpubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3);
    expect(readerLocationLabel(locator), 'Chapter 4');
    expect(readerAnnotationLabel(locator: locator), 'Chapter 4');
  });

  test('an explicit non-empty label wins over the location label', () {
    final locator = PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1);
    expect(
      readerAnnotationLabel(locator: locator, explicitLabel: '  Start  '),
      'Start',
    );
    expect(
      readerAnnotationLabel(locator: locator, explicitLabel: '   '),
      'Page 3',
    );
  });
}
