import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/domain/book_details.dart';
import '../../library/domain/book_format.dart';
import '../application/reading_session_tracker.dart';
import '../data/dictionary_service.dart';
import '../data/epub_document_controller.dart';
import '../data/pdf_reader_document_controller.dart';
import '../data/translation_service.dart';
import '../data/reading_session_repository.dart';
import '../domain/highlight.dart';
import '../domain/reader_document_controller.dart';
import 'widgets/epub_reader_surface.dart';
import 'widgets/pdf_reader_surface.dart';

/// Creates the document controller for an opened book.
typedef ReaderDocumentControllerFactory = ReaderDocumentController Function(
  BookDetails book,
  String filePath,
);

/// Builds the reading time tracker for one opened book. Tests override this.
typedef ReadingSessionTrackerFactory = ReadingSessionTracker Function(
  String bookId,
);

final readingSessionTrackerFactoryProvider =
    Provider<ReadingSessionTrackerFactory>((ref) {
      final repository = ref.watch(readingSessionRepositoryProvider);
      return (bookId) => ReadingSessionTracker(
        bookId: bookId,
        repository: repository,
        idleTimeout: ReadingSessionTracker.defaultIdleTimeout,
        clock: () => DateTime.now().toUtc(),
      );
    });

/// Builds the document surface for an opened book.
typedef ReaderSurfaceBuilder = Widget Function({
  required BuildContext context,
  required ReaderDocumentController controller,
  required String filePath,
  required int initialPageNumber,
  required List<Highlight> highlights,
  required ValueChanged<Highlight> onHighlightTap,
  required VoidCallback onCreateHighlight,
  required VoidCallback onBack,
});

/// Builds the EPUB document controller for one file. Tests override this.
typedef EpubDocumentControllerBuilder = EpubDocumentController Function(
  String filePath, {
  int? pageCount,
});

final epubDocumentControllerBuilderProvider =
    Provider<EpubDocumentControllerBuilder>((ref) {
      return (filePath, {pageCount}) => EpubDocumentController(
        filePath: filePath,
        initialPageCount: pageCount,
      );
    });

/// Looks up dictionary definitions for the selected reader text.
final dictionaryServiceProvider = Provider<DictionaryService>((ref) {
  return const WiktionaryDictionaryService();
});

/// Translates selected reader text.
final translationServiceProvider = Provider<TranslationService>((ref) {
  return const MyMemoryTranslationService();
});

/// The default format-aware document controller factory.
final readerDocumentControllerFactoryProvider =
    Provider<ReaderDocumentControllerFactory>((ref) {
      final epubBuilder = ref.watch(epubDocumentControllerBuilderProvider);
      return (book, filePath) => switch (book.format) {
        BookFormat.pdf => PdfReaderDocumentController(filePath: filePath),
        BookFormat.epub => epubBuilder(filePath, pageCount: book.pageCount),
      };
    });

/// The default format-aware surface builder. Tests override this provider.
final readerSurfaceBuilderProvider = Provider<ReaderSurfaceBuilder>((ref) {
  return ({
    required context,
    required controller,
    required filePath,
    required initialPageNumber,
    required highlights,
    required onHighlightTap,
    required onCreateHighlight,
    required onBack,
  }) {
    if (controller is PdfReaderDocumentController) {
      return PdfReaderSurface(
        controller: controller,
        filePath: filePath,
        initialPageNumber: initialPageNumber,
        highlights: highlights,
        onHighlightTap: onHighlightTap,
        onCreateHighlight: onCreateHighlight,
        onBack: onBack,
      );
    }
    if (controller is EpubDocumentController) {
      return EpubReaderSurface(
        controller: controller,
        highlights: highlights,
        onHighlightTap: onHighlightTap,
        onCreateHighlight: onCreateHighlight,
        onBack: onBack,
      );
    }
    return const Center(child: Text('The document viewer is not available.'));
  };
});
