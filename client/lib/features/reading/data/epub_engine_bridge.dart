import 'dart:async';
import 'dart:convert';

/// Metadata reported by the EPUB engine when a book becomes ready.
class EpubBookMetadata {
  const EpubBookMetadata({
    required this.title,
    required this.author,
    this.language,
  });

  final String title;
  final String author;
  final String? language;

  factory EpubBookMetadata.fromJson(Map<String, dynamic> json) {
    final title = json['title'];
    final author = json['author'];
    final language = json['language'];
    if (title is! String || author is! String) {
      throw const FormatException('Invalid EPUB metadata payload.');
    }
    return EpubBookMetadata(
      title: title,
      author: author,
      language: language is String && language.isNotEmpty ? language : null,
    );
  }
}

/// One nested EPUB table of contents entry.
class EpubTocEntry {
  const EpubTocEntry({
    required this.label,
    this.href,
    this.children = const [],
  });

  final String label;
  final String? href;
  final List<EpubTocEntry> children;

  factory EpubTocEntry.fromJson(Map<String, dynamic> json) {
    final label = json['label'];
    final href = json['href'];
    final rawChildren = json['children'];
    if (label is! String || (href != null && href is! String)) {
      throw const FormatException('Invalid EPUB TOC entry.');
    }
    final children = <EpubTocEntry>[];
    if (rawChildren != null) {
      if (rawChildren is! List) {
        throw const FormatException('Invalid EPUB TOC children.');
      }
      for (final rawChild in rawChildren) {
        if (rawChild is! Map) {
          throw const FormatException('Invalid EPUB TOC child.');
        }
        children.add(
          EpubTocEntry.fromJson(Map<String, dynamic>.from(rawChild)),
        );
      }
    }
    return EpubTocEntry(
      label: label,
      href: href is String && href.isNotEmpty ? href : null,
      children: children,
    );
  }
}

/// Base type for typed events emitted by the EPUB engine bridge.
sealed class EpubEngineEvent {
  const EpubEngineEvent();
}

/// The engine opened the book and reported metadata and outline.
class EpubEngineReady extends EpubEngineEvent {
  const EpubEngineReady({required this.metadata, required this.toc});

  final EpubBookMetadata metadata;
  final List<EpubTocEntry> toc;
}

/// The visible location changed.
class EpubEngineRelocated extends EpubEngineEvent {
  const EpubEngineRelocated({
    required this.cfi,
    required this.sectionIndex,
    required this.fraction,
    this.tocLabel,
  });

  final String cfi;
  final int sectionIndex;
  final double fraction;
  final String? tocLabel;
}

/// The engine or bridge reported an error.
class EpubEngineError extends EpubEngineEvent {
  const EpubEngineError({this.command, required this.message});

  final String? command;
  final String message;
}

/// The bridge page or engine closed.
class EpubEngineClosed extends EpubEngineEvent {
  const EpubEngineClosed({this.reason});

  final String? reason;
}

/// Capability for a bridge that owns a loopback host and can produce the book
/// URL used by the open command.
abstract interface class EpubBookUrlProvider {
  Future<Uri> prepareBookUrl();
}

/// Commands and events for one open EPUB document.
///
/// The interface owns no widget. The WebView implementation is layered on top
/// of it by [WebViewEpubEngineBridge]; tests use a fake bridge.
abstract interface class EpubEngineBridge {
  Stream<EpubEngineEvent> get events;

  Future<void> openBook(String bookUrl);

  Future<void> goTo(String target);

  Future<void> nextPage();

  Future<void> previousPage();

  Future<void> goToFraction(double fraction);

  Future<void> requestToc();

  Future<void> deselect();

  void dispose();
}

/// JSON encoding and decoding for the EPUB bridge protocol.
abstract final class EpubBridgeProtocol {
  static const String handlerName = 'wiseEpubBridge';

  static String encodeCommand(Map<String, Object?> command) {
    return jsonEncode(command);
  }

  /// Builds the JavaScript that delivers one command to the bridge page.
  static String commandScript(Map<String, Object?> command) {
    final encoded = encodeCommand(command);
    return 'window.wiseEpubBridge?.receive(${jsonEncode(encoded)});';
  }

  /// Whether a raw bridge payload is the internal page-ready handshake.
  static bool isPageReady(Object? payload) {
    final map = _decodeMap(payload);
    return map != null && map['type'] == 'pageReady';
  }

  /// Decodes one raw bridge payload. Returns null for malformed or unknown
  /// events so a bad payload can never crash the reader.
  static EpubEngineEvent? tryDecodeEvent(Object? payload) {
    final map = _decodeMap(payload);
    if (map == null) return null;
    try {
      return switch (map['type']) {
        'ready' => _decodeReady(map),
        'relocated' => _decodeRelocated(map),
        'error' => _decodeError(map),
        'closed' => _decodeClosed(map),
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _decodeMap(Object? payload) {
    try {
      Object? decoded = payload;
      if (decoded is String) {
        decoded = jsonDecode(decoded);
      }
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  static EpubEngineReady _decodeReady(Map<String, dynamic> map) {
    final rawMetadata = map['metadata'];
    final rawToc = map['toc'];
    if (rawMetadata is! Map || rawToc is! List) {
      throw const FormatException('Invalid ready payload.');
    }
    final metadata = EpubBookMetadata.fromJson(
      Map<String, dynamic>.from(rawMetadata),
    );
    final toc = <EpubTocEntry>[];
    for (final rawEntry in rawToc) {
      if (rawEntry is! Map) {
        throw const FormatException('Invalid TOC payload.');
      }
      toc.add(EpubTocEntry.fromJson(Map<String, dynamic>.from(rawEntry)));
    }
    return EpubEngineReady(metadata: metadata, toc: toc);
  }

  static EpubEngineRelocated _decodeRelocated(Map<String, dynamic> map) {
    final cfi = map['cfi'];
    final sectionIndex = map['sectionIndex'];
    final fraction = map['fraction'];
    final tocLabel = map['tocLabel'] ?? map['chapterLabel'];
    if (cfi is! String || !cfi.startsWith('epubcfi(')) {
      throw const FormatException('Invalid relocated CFI.');
    }
    if (sectionIndex is! num ||
        !sectionIndex.isFinite ||
        sectionIndex < 0 ||
        sectionIndex != sectionIndex.roundToDouble()) {
      throw const FormatException('Invalid relocated section index.');
    }
    if (fraction is! num || !fraction.isFinite) {
      throw const FormatException('Invalid relocated fraction.');
    }
    return EpubEngineRelocated(
      cfi: cfi,
      sectionIndex: sectionIndex.toInt(),
      fraction: fraction.toDouble().clamp(0.0, 1.0),
      tocLabel: tocLabel is String && tocLabel.isNotEmpty ? tocLabel : null,
    );
  }

  static EpubEngineError _decodeError(Map<String, dynamic> map) {
    final message = map['message'];
    if (message is! String || message.isEmpty) {
      throw const FormatException('Invalid error payload.');
    }
    final command = map['command'];
    return EpubEngineError(
      command: command is String && command.isNotEmpty ? command : null,
      message: message,
    );
  }

  static EpubEngineClosed _decodeClosed(Map<String, dynamic> map) {
    final reason = map['reason'];
    return EpubEngineClosed(
      reason: reason is String && reason.isNotEmpty ? reason : null,
    );
  }
}
