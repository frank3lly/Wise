import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dart_pdf_reader/dart_pdf_reader_io.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../domain/book_format.dart';
import '../domain/book_title.dart';
import 'book_metadata.dart';

/// The first-page render used for PDF covers.
class RenderedPdfCover {
  const RenderedPdfCover({required this.pageCount, this.bytes});

  /// Page count read from the opened document.
  final int pageCount;

  /// JPEG encoded cover bytes, or null when the page could not be rendered.
  final Uint8List? bytes;
}

/// Renders the first page of a PDF as a cover.
abstract interface class PdfCoverRenderer {
  Future<RenderedPdfCover> render(String filePath);
}

/// Renders the first page with pdfrx, the renderer used by the PDF reader.
class PdfrxCoverRenderer implements PdfCoverRenderer {
  const PdfrxCoverRenderer();

  @override
  Future<RenderedPdfCover> render(String filePath) async {
    await pdfrxFlutterInitialize();

    PdfDocument? document;
    PdfImage? rendered;
    try {
      document = await PdfDocument.openFile(filePath);
      final pageCount = document.pages.length;
      if (pageCount == 0) return const RenderedPdfCover(pageCount: 0);

      final page = document.pages.first;
      const coverWidth = 600;
      final aspect = page.width <= 0 ? 1.0 : page.height / page.width;
      final coverHeight = (coverWidth * aspect).round().clamp(1, 100000);
      rendered = await page.render(width: coverWidth, height: coverHeight);
      if (rendered == null) return RenderedPdfCover(pageCount: pageCount);

      final image = img.Image.fromBytes(
        width: rendered.width,
        height: rendered.height,
        bytes: rendered.pixels.buffer,
        bytesOffset: rendered.pixels.offsetInBytes,
        numChannels: 4,
        order: img.ChannelOrder.bgra,
      );
      final encoded = img.encodeJpg(image, quality: 85);
      return RenderedPdfCover(pageCount: pageCount, bytes: encoded);
    } finally {
      rendered?.dispose();
      await document?.dispose();
    }
  }
}

/// Reads the PDF information dictionary and page count, and renders a cover.
class PdfBookMetadataExtractor implements BookMetadataExtractor {
  const PdfBookMetadataExtractor({
    this.coverRenderer = const PdfrxCoverRenderer(),
    this.informationTimeout = const Duration(seconds: 15),
    this.coverTimeout = const Duration(seconds: 25),
  });

  final PdfCoverRenderer coverRenderer;
  final Duration informationTimeout;
  final Duration coverTimeout;

  @override
  Future<ExtractedBookMetadata> extract({
    required String filePath,
    required BookFormat format,
  }) async {
    if (format != BookFormat.pdf) {
      throw const BookMetadataException('This extractor only reads PDF files.');
    }

    _PdfInformation? information;
    Object? informationError;
    try {
      information = await _readInformation(filePath)
          .timeout(informationTimeout);
    } catch (error) {
      informationError = error;
    }

    RenderedPdfCover? cover;
    Object? coverError;
    try {
      cover = await coverRenderer.render(filePath).timeout(coverTimeout);
    } catch (error) {
      coverError = error;
    }

    if (information == null && cover == null) {
      throw BookMetadataException(
        _failureMessage(informationError, coverError),
      );
    }

    final fileName = p.basename(filePath);
    final author = _emptyToNull(information?.author ?? '');
    return ExtractedBookMetadata(
      title:
          _usableTitle(information?.title, fileName) ??
          bookTitleFromFileName(fileName),
      description:
          _emptyToNull(information?.subject ?? '') ??
          _emptyToNull(information?.keywords ?? ''),
      authorNames: author == null ? const [] : [author],
      pageCount: information?.pageCount ?? cover?.pageCount,
      coverBytes: cover?.bytes,
      coverMimeType: cover?.bytes == null ? null : 'image/jpeg',
    );
  }

  Future<_PdfInformation> _readInformation(String filePath) {
    return Isolate.run(() => _readPdfInformation(filePath));
  }

  Future<_PdfInformation> _readPdfInformation(String filePath) async {
    final file = await File(filePath).open();
    try {
      final document = await PDFParser(FileStream(file)).parse();
      final info = await document.resolve<PDFDictionary>(
        document.mainTrailer[PDFNames.info],
      );

      String? read(PDFName key) {
        final value = info?[key];
        if (value is PDFStringLike) return value.asString();
        return null;
      }

      int? pageCount;
      try {
        // Read the page tree root's /Count directly. Traversing every page
        // through dart_pdf_reader resolves each page object one at a time and
        // is extremely slow on PDFs saved with many xref updates (for example
        // "The Habit of Loving", 260 pages, 2,600+ xref sections).
        final catalog = await document.catalog;
        final pages = await document.resolve<PDFDictionary>(
          catalog.dictionary[PDFNames.pages],
        );
        final count = pages?[PDFNames.count];
        if (count is PDFNumber) {
          final value = count.toInt();
          if (value > 0) pageCount = value;
        }
      } catch (_) {
        // The cover renderer can still provide the page count.
      }

      return _PdfInformation(
        title: read(PDFNames.title),
        author: read(PDFNames.author),
        subject: read(PDFNames.subject),
        keywords: read(PDFNames.keywords),
        pageCount: pageCount,
      );
    } finally {
      await file.close();
    }
  }

  String _failureMessage(Object? informationError, Object? coverError) {
    final errors = [informationError, coverError].whereType<Object>();
    final hasPasswordError = errors.any(
      (error) => error is PdfPasswordException,
    );
    final text = errors
        .map((error) => error.toString())
        .join(' ')
        .toLowerCase();
    if (hasPasswordError ||
        text.contains('password') ||
        text.contains('encrypt')) {
      return 'Encrypted PDFs are not supported yet.';
    }
    return 'The PDF file could not be read.';
  }

  String? _usableTitle(String? title, String fileName) {
    final trimmed = _emptyToNull(title ?? '');
    if (trimmed == null) return null;
    final lower = trimmed.toLowerCase();
    if (lower.endsWith('.pdf') || lower.endsWith('.epub')) return null;
    if (lower == fileName.toLowerCase()) return null;
    return trimmed;
  }

  String? _emptyToNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class _PdfInformation {
  const _PdfInformation({
    this.title,
    this.author,
    this.subject,
    this.keywords,
    this.pageCount,
  });

  final String? title;
  final String? author;
  final String? subject;
  final String? keywords;
  final int? pageCount;
}
