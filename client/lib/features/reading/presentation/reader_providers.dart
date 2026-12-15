import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/domain/book_details.dart';
import '../data/pdf_reader_document_controller.dart';
import '../domain/highlight.dart';
import '../domain/reader_document_controller.dart';
import 'widgets/pdf_reader_surface.dart';

/// Creates the document controller for an opened book.
typedef ReaderDocumentControllerFactory = ReaderDocumentController Function(
  BookDetails book,
  String filePath,
);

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

/// The default document controller factory. Tests override this provider.
final readerDocumentControllerFactoryProvider =
    Provider<ReaderDocumentControllerFactory>((ref) {
      return (book, filePath) =>
          PdfReaderDocumentController(filePath: filePath);
    });

/// The default PDF surface builder. Tests override this provider with a fake.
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
    final pdfController = controller;
    if (pdfController is! PdfReaderDocumentController) {
      return const Center(child: Text('The PDF viewer is not available.'));
    }
    return PdfReaderSurface(
      controller: pdfController,
      filePath: filePath,
      initialPageNumber: initialPageNumber,
      highlights: highlights,
      onHighlightTap: onHighlightTap,
      onCreateHighlight: onCreateHighlight,
      onBack: onBack,
    );
  };
});
