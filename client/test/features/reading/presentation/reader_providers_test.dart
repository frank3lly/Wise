import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/library/domain/book_details.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/library/domain/reading_status.dart';
import 'package:wise/features/reading/application/reading_session_tracker.dart';
import 'package:wise/features/reading/data/epub_document_controller.dart';
import 'package:wise/features/reading/data/pdf_reader_document_controller.dart';
import 'package:wise/features/reading/data/reading_session_repository.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/widgets/epub_reader_surface.dart';
import 'package:wise/features/reading/presentation/widgets/pdf_reader_surface.dart';

import '../../../helpers/fake_epub_bridge.dart';
import '../../../helpers/reading_session_tracker_test_support.dart';

BookDetails book(BookFormat format) {
  return BookDetails(
    id: 'book',
    title: 'Book',
    authors: const [],
    format: format,
    status: ReadingStatus.toRead,
    fileHash: 'a' * 64,
    fileSize: 10,
    filePath: 'books/book.${format.extension}',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
    importedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  test('factory creates the format-specific document controller', () async {
    final bridge = FakeEpubEngineBridge();
    EpubDocumentController? epubController;
    final container = ProviderContainer(
      overrides: [
        epubDocumentControllerBuilderProvider.overrideWithValue((
          filePath, {
          pageCount,
        }) {
          epubController = EpubDocumentController(
            filePath: filePath,
            bridge: bridge,
            initialPageCount: pageCount,
          );
          return epubController!;
        }),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(() {
      epubController?.dispose();
      if (!bridge.disposed) bridge.dispose();
    });
    final factory = container.read(readerDocumentControllerFactoryProvider);

    final pdf = factory(book(BookFormat.pdf), 'books/book.pdf');
    expect(pdf, isA<PdfReaderDocumentController>());
    pdf.dispose();

    final epub = factory(book(BookFormat.epub), 'books/book.epub');
    expect(epub, isA<EpubDocumentController>());
    expect(identical(epub, epubController), isTrue);
    epub.dispose();
  });

  test('session tracker factory uses the repository and default timeout', () {
    final repository = FakeReadingSessionRepository();
    final container = ProviderContainer(
      overrides: [
        readingSessionRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    final tracker = container.read(readingSessionTrackerFactoryProvider)(
      'book',
    );

    expect(tracker.bookId, 'book');
    expect(tracker.repository, same(repository));
    expect(tracker.idleTimeout, ReadingSessionTracker.defaultIdleTimeout);
    expect(tracker.idleTimeout, const Duration(minutes: 2));
  });

  testWidgets('surface builder uses format-specific surfaces', (tester) async {
    final bridge = FakeEpubEngineBridge();
    final epubController = EpubDocumentController(
      filePath: 'books/book.epub',
      bridge: bridge,
    );
    final pdfController = PdfReaderDocumentController(
      filePath: 'books/book.pdf',
    );
    addTearDown(() {
      epubController.dispose();
      pdfController.dispose();
      if (!bridge.disposed) bridge.dispose();
    });
    Object? pdfSurface;
    Object? epubSurface;

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, child) {
            final builder = ref.watch(readerSurfaceBuilderProvider);
            pdfSurface = builder(
              context: context,
              controller: pdfController,
              filePath: 'books/book.pdf',
              initialPageNumber: 1,
              highlights: const [],
              onHighlightTap: (_) {},
              onCreateHighlight: () {},
              onBack: () {},
            );
            epubSurface = builder(
              context: context,
              controller: epubController,
              filePath: 'books/book.epub',
              initialPageNumber: 1,
              highlights: const [],
              onHighlightTap: (_) {},
              onCreateHighlight: () {},
              onBack: () {},
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(pdfSurface, isA<PdfReaderSurface>());
    expect(epubSurface, isA<EpubReaderSurface>());
  });
}
