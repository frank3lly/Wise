import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/library/domain/book_file_name.dart';
import 'package:wise/features/library/domain/book_format.dart';

void main() {
  test('suggests a safe base name from a book title', () {
    expect(
      suggestedBookFileBaseName('The Quiet Slope', BookFormat.epub),
      'The Quiet Slope',
    );
    expect(
      suggestedBookFileBaseName('  Chapter 1: A / B?  ', BookFormat.pdf),
      'Chapter 1 A B',
    );
    expect(
      suggestedBookFileBaseName('Already named.pdf', BookFormat.pdf),
      'Already named',
    );
    expect(suggestedBookFileBaseName('CON', BookFormat.pdf), 'CON_book');
    expect(suggestedBookFileBaseName('   ', BookFormat.epub), 'epub_book');
  });

  test('normalizes a matching extension and validates names', () {
    expect(
      normalizeBookFileBaseName('My Book.EPUB', BookFormat.epub),
      'My Book',
    );
    expect(validateBookFileBaseName('My Book', BookFormat.pdf), isNull);
    expect(validateBookFileBaseName('   ', BookFormat.pdf), isNotNull);
    expect(validateBookFileBaseName('a/b', BookFormat.pdf), isNotNull);
    expect(validateBookFileBaseName('a:b', BookFormat.pdf), isNotNull);
    expect(validateBookFileBaseName('name.', BookFormat.pdf), isNotNull);
    expect(validateBookFileBaseName('con', BookFormat.pdf), isNotNull);
  });
}
