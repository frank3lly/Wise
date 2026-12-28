import 'dart:async';
import 'dart:convert';

import '../domain/highlight.dart';
import '../domain/reader_selection.dart';
import '../domain/reader_preferences.dart';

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
    this.page,
    this.pageCount,
  });

  final String cfi;
  final int sectionIndex;
  final double fraction;
  final String? tocLabel;
  final int? page;
  final int? pageCount;
}

/// One EPUB search match returned by the engine.
class EpubSearchResult {
  const EpubSearchResult({
    required this.cfi,
    required this.excerpt,
    this.sectionIndex,
    this.chapterLabel,
    this.page,
  });

  final String cfi;
  final String excerpt;
  final int? sectionIndex;
  final String? chapterLabel;
  final int? page;

  factory EpubSearchResult.fromJson(Map<String, dynamic> json) {
    final cfi = json['cfi'];
    final excerpt = json['excerpt'];
    final sectionIndex = json['sectionIndex'];
    final chapterLabel = json['chapterLabel'];
    final page = json['page'];
    if (cfi is! String || !cfi.startsWith('epubcfi(')) {
      throw const FormatException('Invalid EPUB search result CFI.');
    }
    if (excerpt is! String) {
      throw const FormatException('Invalid EPUB search result excerpt.');
    }
    return EpubSearchResult(
      cfi: cfi,
      excerpt: excerpt,
      sectionIndex: sectionIndex is num && sectionIndex >= 0
          ? sectionIndex.toInt()
          : null,
      chapterLabel: chapterLabel is String && chapterLabel.trim().isNotEmpty
          ? chapterLabel.trim()
          : null,
      page: page is num && page.isFinite && page >= 1 ? page.toInt() : null,
    );
  }
}

/// A search query started.
class EpubEngineSearchStarted extends EpubEngineEvent {
  const EpubEngineSearchStarted({required this.query});

  final String query;
}

/// The engine reported search progress for one section.
class EpubEngineSearchProgress extends EpubEngineEvent {
  const EpubEngineSearchProgress({
    required this.query,
    required this.progress,
    this.sectionIndex,
    this.hasText,
  });

  final String query;
  final double progress;
  final int? sectionIndex;
  final bool? hasText;
}

/// The engine returned a batch of search matches.
class EpubEngineSearchResults extends EpubEngineEvent {
  const EpubEngineSearchResults({
    required this.query,
    required this.results,
    required this.total,
  });

  final String query;
  final List<EpubSearchResult> results;
  final int total;
}

/// The engine finished scanning the book for a query.
class EpubEngineSearchComplete extends EpubEngineEvent {
  const EpubEngineSearchComplete({
    required this.query,
    required this.total,
    this.textlessSections = 0,
  });

  final String query;
  final int total;
  final int textlessSections;
}

/// The engine cleared its search highlights.
class EpubEngineSearchCleared extends EpubEngineEvent {
  const EpubEngineSearchCleared();
}

/// A persistent EPUB highlight annotation sent to the engine overlay.
class EpubHighlightAnnotation {
  const EpubHighlightAnnotation({
    required this.id,
    required this.cfiRange,
    required this.color,
  });

  final String id;
  final String cfiRange;
  final HighlightColor color;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'cfiRange': cfiRange,
      'color': color.wireValue,
    };
  }
}

/// The engine reported a text selection in one rendered section.
class EpubEngineSelection extends EpubEngineEvent {
  const EpubEngineSelection({
    required this.text,
    this.cfi,
    this.cfiRange,
    this.sectionIndex,
    this.layout,
  });

  final String text;
  final String? cfi;
  final String? cfiRange;
  final int? sectionIndex;
  final ReaderSelectionLayout? layout;
}

/// The engine reported a tap on a persistent highlight annotation.
class EpubEngineAnnotationTap extends EpubEngineEvent {
  const EpubEngineAnnotationTap({
    this.id,
    required this.cfiRange,
    this.color,
    this.sectionIndex,
  });

  final String? id;
  final String cfiRange;
  final String? color;
  final int? sectionIndex;
}

/// The engine rejected a selection that cannot be represented as one range.
class EpubEngineSelectionRejected extends EpubEngineEvent {
  const EpubEngineSelectionRejected({required this.message});

  final String message;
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

/// The mouse reached or left the top or bottom reader edge on desktop.
class EpubEnginePointerEdge extends EpubEngineEvent {
  const EpubEnginePointerEdge({required this.edge});

  /// Either `top`, `bottom`, or `none`.
  final String edge;
}

/// Resolved chapter labels for annotation CFIs.
class EpubEngineChapterLabels extends EpubEngineEvent {
  const EpubEngineChapterLabels({
    required this.requestId,
    required this.labels,
  });

  final int? requestId;

  /// Non-empty labels keyed by the requested CFI.
  final Map<String, String> labels;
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

  Future<void> openBook(String bookUrl, {int? pageCount});

  Future<void> goTo(String target);

  Future<void> nextPage();

  Future<void> previousPage();

  Future<void> goToFraction(double fraction);

  Future<void> requestToc();

  Future<void> applyStyle(EpubReaderStyle style);

  Future<void> search(String query);

  Future<void> clearSearch();

  Future<void> goToSearchResult(String cfi);

  Future<void> setAnnotations(List<EpubHighlightAnnotation> annotations);

  Future<void> deselect();

  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  });

  Future<void> resolveChapterLabels(
    List<String> cfis, {
    required int requestId,
  });

  void dispose();
}

/// Style payload sent to the EPUB engine.
class EpubReaderStyle {
  const EpubReaderStyle({
    required this.fontSize,
    required this.lineHeight,
    required this.margin,
    required this.fontFamily,
    required this.themeName,
    required this.background,
    required this.text,
    required this.muted,
    required this.line,
    required this.link,
    this.zen = false,
  });

  factory EpubReaderStyle.fromPreferences(
    ReaderPreferences preferences, {
    bool zen = false,
  }) {
    final palette = preferences.theme.palette;
    return EpubReaderStyle(
      fontSize: preferences.fontSize,
      lineHeight: preferences.lineHeight,
      margin: preferences.margin,
      fontFamily: 'Literata',
      themeName: preferences.theme.wireValue,
      background: palette.backgroundHex,
      text: palette.textHex,
      muted: palette.mutedHex,
      line: palette.lineHex,
      link: palette.linkHex,
      zen: zen,
    );
  }

  final double fontSize;
  final double lineHeight;
  final ReaderMargin margin;
  final String fontFamily;
  final String themeName;
  final String background;
  final String text;
  final String muted;
  final String line;
  final String link;

  /// Whether the reader is in Zen mode and should use minimal margins.
  final bool zen;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'fontSize': fontSize,
      'lineHeight': lineHeight,
      'margin': margin.wireValue,
      'fontFamily': fontFamily,
      'zen': zen,
      'theme': <String, Object?>{
        'name': themeName,
        'background': background,
        'text': text,
        'muted': muted,
        'line': line,
        'link': link,
      },
    };
  }

  Map<String, Object?> toCommand() {
    return <String, Object?>{'type': 'style', ...toJson()};
  }

  @override
  bool operator ==(Object other) {
    return other is EpubReaderStyle &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.margin == margin &&
        other.fontFamily == fontFamily &&
        other.themeName == themeName &&
        other.background == background &&
        other.text == text &&
        other.muted == muted &&
        other.line == line &&
        other.link == link &&
        other.zen == zen;
  }

  @override
  int get hashCode => Object.hash(
    fontSize,
    lineHeight,
    margin,
    fontFamily,
    themeName,
    background,
    text,
    muted,
    line,
    link,
    zen,
  );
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
        'searchStarted' => _decodeSearchStarted(map),
        'searchProgress' => _decodeSearchProgress(map),
        'searchResults' => _decodeSearchResults(map),
        'searchComplete' => _decodeSearchComplete(map),
        'searchCleared' => const EpubEngineSearchCleared(),
        'selection' => _decodeSelection(map),
        'selectionRejected' => _decodeSelectionRejected(map),
        'annotationTap' => _decodeAnnotationTap(map),
        'pointerEdge' => _decodePointerEdge(map),
        'chapterLabels' => _decodeChapterLabels(map),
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
    final page = map['page'];
    final pageCount = map['pageCount'];
    return EpubEngineRelocated(
      cfi: cfi,
      sectionIndex: sectionIndex.toInt(),
      fraction: fraction.toDouble().clamp(0.0, 1.0),
      tocLabel: tocLabel is String && tocLabel.isNotEmpty ? tocLabel : null,
      page: page is num && page.isFinite && page >= 1 ? page.toInt() : null,
      pageCount: pageCount is num && pageCount.isFinite && pageCount >= 1
          ? pageCount.toInt()
          : null,
    );
  }

  static EpubEngineSearchStarted _decodeSearchStarted(
    Map<String, dynamic> map,
  ) {
    final query = map['query'];
    if (query is! String || query.isEmpty) {
      throw const FormatException('Invalid search query payload.');
    }
    return EpubEngineSearchStarted(query: query);
  }

  static EpubEngineSearchProgress _decodeSearchProgress(
    Map<String, dynamic> map,
  ) {
    final query = map['query'];
    final progress = map['progress'];
    if (query is! String || query.isEmpty) {
      throw const FormatException('Invalid search progress query.');
    }
    if (progress is! num || !progress.isFinite) {
      throw const FormatException('Invalid search progress value.');
    }
    final sectionIndex = map['sectionIndex'];
    final hasText = map['hasText'];
    return EpubEngineSearchProgress(
      query: query,
      progress: progress.toDouble().clamp(0.0, 1.0),
      sectionIndex: sectionIndex is num && sectionIndex >= 0
          ? sectionIndex.toInt()
          : null,
      hasText: hasText is bool ? hasText : null,
    );
  }

  static EpubEngineSearchResults _decodeSearchResults(
    Map<String, dynamic> map,
  ) {
    final query = map['query'];
    final rawResults = map['results'];
    final total = map['total'];
    if (query is! String || query.isEmpty || rawResults is! List) {
      throw const FormatException('Invalid search results payload.');
    }
    final results = <EpubSearchResult>[];
    for (final rawResult in rawResults) {
      if (rawResult is! Map) {
        throw const FormatException('Invalid search result item.');
      }
      results.add(
        EpubSearchResult.fromJson(Map<String, dynamic>.from(rawResult)),
      );
    }
    if (total is! num || total < results.length) {
      throw const FormatException('Invalid search result total.');
    }
    return EpubEngineSearchResults(
      query: query,
      results: results,
      total: total.toInt(),
    );
  }

  static EpubEngineSearchComplete _decodeSearchComplete(
    Map<String, dynamic> map,
  ) {
    final query = map['query'];
    final total = map['total'];
    final textlessSections = map['textlessSections'];
    if (query is! String || query.isEmpty) {
      throw const FormatException('Invalid search completion query.');
    }
    if (total is! num || total < 0) {
      throw const FormatException('Invalid search completion total.');
    }
    return EpubEngineSearchComplete(
      query: query,
      total: total.toInt(),
      textlessSections: textlessSections is num && textlessSections >= 0
          ? textlessSections.toInt()
          : 0,
    );
  }

  static EpubEngineSelection _decodeSelection(Map<String, dynamic> map) {
    final text = map['text'];
    final cfi = map['cfi'];
    final cfiRange = map['cfiRange'];
    final sectionIndex = map['sectionIndex'];
    if (text != null && text is! String) {
      throw const FormatException('Invalid selection text.');
    }
    if (cfi != null && cfi is! String) {
      throw const FormatException('Invalid selection CFI.');
    }
    if (cfiRange != null && cfiRange is! String) {
      throw const FormatException('Invalid selection CFI range.');
    }
    return EpubEngineSelection(
      text: (text as String?) ?? '',
      cfi: cfi is String && cfi.isNotEmpty ? cfi : null,
      cfiRange: cfiRange is String && cfiRange.isNotEmpty ? cfiRange : null,
      sectionIndex: sectionIndex is num && sectionIndex >= 0
          ? sectionIndex.toInt()
          : null,
      layout: _decodeSelectionLayout(map['layout']),
    );
  }

  static ReaderSelectionLayout? _decodeSelectionLayout(Object? raw) {
    if (raw is! Map) return null;
    final rawBoxes = raw['boxes'];
    final rawStart = raw['start'];
    final rawEnd = raw['end'];
    final rawViewport = raw['viewport'];
    if (rawBoxes is! List ||
        rawStart is! Map ||
        rawEnd is! Map ||
        rawViewport is! Map) {
      return null;
    }
    double? number(Object? value) {
      if (value is! num || !value.isFinite) return null;
      return value.toDouble();
    }

    final viewportWidth = number(rawViewport['width']);
    final viewportHeight = number(rawViewport['height']);
    if (viewportWidth == null ||
        viewportHeight == null ||
        viewportWidth <= 0 ||
        viewportHeight <= 0) {
      return null;
    }
    final startX = number(rawStart['x']);
    final startY = number(rawStart['y']);
    final endX = number(rawEnd['x']);
    final endY = number(rawEnd['y']);
    if (startX == null || startY == null || endX == null || endY == null) {
      return null;
    }
    final boxes = <ReaderSelectionRect>[];
    for (final rawBox in rawBoxes) {
      if (rawBox is! Map) return null;
      final left = number(rawBox['left']);
      final top = number(rawBox['top']);
      final width = number(rawBox['width']);
      final height = number(rawBox['height']);
      if (left == null ||
          top == null ||
          width == null ||
          height == null ||
          width <= 0 ||
          height <= 0) {
        return null;
      }
      boxes.add(
        ReaderSelectionRect(left: left, top: top, width: width, height: height),
      );
    }
    if (boxes.isEmpty) return null;
    return ReaderSelectionLayout(
      boxes: List.unmodifiable(boxes),
      start: ReaderSelectionPoint(x: startX, y: startY),
      end: ReaderSelectionPoint(x: endX, y: endY),
      viewportWidth: viewportWidth,
      viewportHeight: viewportHeight,
      customSelection: raw['customSelection'] == true,
    );
  }

  static EpubEngineSelectionRejected _decodeSelectionRejected(
    Map<String, dynamic> map,
  ) {
    final message = map['message'];
    if (message is! String || message.trim().isEmpty) {
      throw const FormatException('Invalid selection rejection message.');
    }
    return EpubEngineSelectionRejected(message: message.trim());
  }

  static EpubEngineAnnotationTap _decodeAnnotationTap(
    Map<String, dynamic> map,
  ) {
    final cfiRange = map['cfiRange'];
    if (cfiRange is! String || !cfiRange.startsWith('epubcfi(')) {
      throw const FormatException('Invalid annotation tap range.');
    }
    final id = map['id'];
    final color = map['color'];
    final sectionIndex = map['sectionIndex'];
    return EpubEngineAnnotationTap(
      id: id is String && id.isNotEmpty ? id : null,
      cfiRange: cfiRange,
      color: color is String && color.isNotEmpty ? color : null,
      sectionIndex: sectionIndex is num && sectionIndex >= 0
          ? sectionIndex.toInt()
          : null,
    );
  }

  static EpubEnginePointerEdge _decodePointerEdge(Map<String, dynamic> map) {
    final edge = map['edge'];
    if (edge != 'top' && edge != 'bottom' && edge != 'none') {
      throw const FormatException('Invalid pointer edge payload.');
    }
    return EpubEnginePointerEdge(edge: edge as String);
  }

  static EpubEngineChapterLabels _decodeChapterLabels(
    Map<String, dynamic> map,
  ) {
    final requestId = map['requestId'];
    final rawLabels = map['labels'];
    if (rawLabels is! Map) {
      throw const FormatException('Invalid chapter labels payload.');
    }
    final labels = <String, String>{};
    for (final entry in rawLabels.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || key.isEmpty) continue;
      if (value is String && value.trim().isNotEmpty) {
        labels[key] = value.trim();
      }
    }
    return EpubEngineChapterLabels(
      requestId: requestId is num && requestId.isFinite
          ? requestId.toInt()
          : null,
      labels: Map.unmodifiable(labels),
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
