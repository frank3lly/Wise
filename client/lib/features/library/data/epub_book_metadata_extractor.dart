import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:epub_core/epub_core.dart';
import 'package:image/image.dart' as img;

import '../domain/book_format.dart';
import 'book_metadata.dart';

/// Reads EPUB metadata and its embedded cover with epub_core.
///
/// Parsing and image work run in a background isolate; only plain data crosses
/// the isolate boundary.
class EpubBookMetadataExtractor implements BookMetadataExtractor {
  const EpubBookMetadataExtractor();

  @override
  Future<ExtractedBookMetadata> extract({
    required String filePath,
    required BookFormat format,
  }) async {
    if (format != BookFormat.epub) {
      throw const BookMetadataException(
        'This extractor only reads EPUB files.',
      );
    }

    final _EpubPayload payload;
    try {
      payload = await Isolate.run(() => _readEpub(filePath));
    } on BookMetadataException {
      rethrow;
    } catch (_) {
      throw const BookMetadataException('The EPUB file could not be read.');
    }

    return ExtractedBookMetadata(
      title: payload.title,
      description: payload.description,
      authorNames: payload.authors,
      coverBytes: payload.coverBytes,
      coverMimeType: payload.coverMimeType,
    );
  }
}

typedef _EpubPayload = ({
  String? title,
  List<String> authors,
  String? description,
  Uint8List? coverBytes,
  String? coverMimeType,
});

Future<_EpubPayload> _readEpub(String filePath) async {
  final bytes = await File(filePath).readAsBytes();

  final EpubBook book;
  try {
    book = EpubBook.fromBytes(bytes);
  } on EpubException catch (error) {
    if (error.code == EpubErrorCode.encryptedResource) {
      throw const BookMetadataException(
        'Encrypted EPUBs are not supported yet.',
      );
    }
    throw const BookMetadataException('The EPUB file could not be read.');
  } catch (_) {
    throw const BookMetadataException('The EPUB file could not be read.');
  }

  if (book.container.encryption.any((entry) => !entry.isFontObfuscation)) {
    throw const BookMetadataException(
      'Encrypted EPUBs are not supported yet.',
    );
  }

  var title = book.metadata.title.trim();
  final authors = [
    for (final creator in book.metadata.creators)
      if (creator.name.trim().isNotEmpty) creator.name.trim(),
  ];
  final description = _plainText(book.metadata.description);

  Uint8List? coverBytes;
  String? coverMimeType;
  final cover = book.cover;
  if (cover != null) {
    try {
      final source = book.readBytes(cover.href);
      if (source != null) {
        final processed = _processCover(source);
        if (processed != null) {
          coverBytes = processed.bytes;
          coverMimeType = processed.mimeType;
        }
      }
    } on EpubException catch (error) {
      if (error.code == EpubErrorCode.encryptedResource) {
        throw const BookMetadataException(
          'Encrypted EPUBs are not supported yet.',
        );
      }
      // A broken cover must not fail the whole import.
    } catch (_) {
      // A broken cover must not fail the whole import.
    }
  }

  return (
    title: title.isEmpty ? null : title,
    authors: authors,
    description: description,
    coverBytes: coverBytes,
    coverMimeType: coverMimeType,
  );
}

_CoverResult? _processCover(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  var image = decoded;
  final longEdge = math.max(image.width, image.height);
  if (longEdge > 1200) {
    image = image.width >= image.height
        ? img.copyResize(
            image,
            width: 1200,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: 1200,
            interpolation: img.Interpolation.average,
          );
  }

  final transparent = _hasTransparency(image);
  final encoded = transparent
      ? img.encodePng(image)
      : img.encodeJpg(image, quality: 85);

  return _CoverResult(
    bytes: encoded,
    mimeType: transparent ? 'image/png' : 'image/jpeg',
  );
}

bool _hasTransparency(img.Image image) {
  if (!image.hasAlpha) return false;
  for (final pixel in image) {
    if (pixel.a < 255) return true;
  }
  return false;
}

String? _plainText(String? markup) {
  if (markup == null) return null;
  var text = markup.replaceAll(RegExp(r'<[^>]*>'), ' ');
  const entities = <String, String>{
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
    '&apos;': "'",
    '&nbsp;': ' ',
  };
  for (final entity in entities.entries) {
    text = text.replaceAll(entity.key, entity.value);
  }
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.isEmpty ? null : text;
}

class _CoverResult {
  const _CoverResult({required this.bytes, required this.mimeType});

  final Uint8List bytes;
  final String mimeType;
}
