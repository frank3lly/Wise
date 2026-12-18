import 'dart:convert';

/// A normalized rectangle relative to the top-left corner of a page.
///
/// X grows to the right and Y grows down. Values are clamped to 0 through 1.
class NormalizedRect {
  factory NormalizedRect({
    required double x,
    required double y,
    required double width,
    required double height,
  }) {
    if (!x.isFinite || !y.isFinite || !width.isFinite || !height.isFinite) {
      throw const FormatException('Rectangle values must be finite.');
    }
    final clampedX = x.clamp(0.0, 1.0);
    final clampedY = y.clamp(0.0, 1.0);
    final clampedWidth = width.clamp(0.0, 1.0 - clampedX);
    final clampedHeight = height.clamp(0.0, 1.0 - clampedY);
    return NormalizedRect._(clampedX, clampedY, clampedWidth, clampedHeight);
  }

  const NormalizedRect._(this.x, this.y, this.width, this.height);

  factory NormalizedRect.fromJson(Map<String, dynamic> json) {
    final x = _readFiniteNumber(json['x'], 'x');
    final y = _readFiniteNumber(json['y'], 'y');
    final width = _readFiniteNumber(json['width'], 'width');
    final height = _readFiniteNumber(json['height'], 'height');
    if (x < 0 ||
        x > 1 ||
        y < 0 ||
        y > 1 ||
        width <= 0 ||
        height <= 0 ||
        x + width > 1 + 1e-9 ||
        y + height > 1 + 1e-9) {
      throw const FormatException(
        'Rectangle bounds must be normalized to the page.',
      );
    }
    return NormalizedRect(x: x, y: y, width: width, height: height);
  }

  final double x;
  final double y;
  final double width;
  final double height;

  double get right => x + width;
  double get bottom => y + height;

  Map<String, Object?> toJson() {
    return <String, Object?>{'x': x, 'y': y, 'width': width, 'height': height};
  }

  @override
  bool operator ==(Object other) {
    return other is NormalizedRect &&
        other.x == x &&
        other.y == y &&
        other.width == width &&
        other.height == height;
  }

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() =>
      'NormalizedRect(x: $x, y: $y, width: $width, height: $height)';
}

/// The format-specific position used by progress, bookmarks and highlights.
sealed class ReadingLocator {
  const ReadingLocator();

  /// The wire discriminator from the API contract.
  String get kind;

  /// The order key used when listing annotations.
  int get sortIndex;

  Map<String, Object?> toJson();

  /// Decodes a locator from its JSON object representation.
  static ReadingLocator fromJson(Map<String, dynamic> json) {
    final kind = json['kind'];
    if (kind == PdfLocator.kindValue) {
      return PdfLocator.fromJson(json);
    }
    if (kind == EpubLocator.kindValue) {
      return EpubLocator.fromJson(json);
    }
    throw FormatException('Unknown or missing locator kind: $kind');
  }

  /// Decodes a locator from a JSON string.
  static ReadingLocator decode(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('Invalid locator JSON: ${error.message}');
    }
    if (decoded is! Map) {
      throw const FormatException('A locator must be a JSON object.');
    }
    return fromJson(Map<String, dynamic>.from(decoded));
  }

  String encode() => jsonEncode(toJson());
}

/// A PDF position with one-based pages and top-left normalized page positions.
class PdfLocator extends ReadingLocator {
  factory PdfLocator({
    required int page,
    required double offsetX,
    required double offsetY,
    required double zoom,
    List<NormalizedRect> rects = const [],
  }) {
    if (page < 1) {
      throw FormatException('Page numbers are one-based, got $page.');
    }
    if (!offsetX.isFinite || !offsetY.isFinite) {
      throw const FormatException('Locator offsets must be finite.');
    }
    if (!zoom.isFinite || zoom <= 0) {
      throw const FormatException('Locator zoom must be a positive number.');
    }
    return PdfLocator._(
      page: page,
      offsetX: offsetX.clamp(0.0, 1.0),
      offsetY: offsetY.clamp(0.0, 1.0),
      zoom: zoom,
      rects: List.unmodifiable(rects),
    );
  }

  const PdfLocator._({
    required this.page,
    required this.offsetX,
    required this.offsetY,
    required this.zoom,
    required this.rects,
  });

  static const String kindValue = 'pdf';

  factory PdfLocator.fromJson(Map<String, dynamic> json) {
    final page = _readPositiveInt(json['page'], 'page');
    final offsetX = _readFiniteNumber(json['offset_x'], 'offset_x');
    final offsetY = _readFiniteNumber(json['offset_y'], 'offset_y');
    final zoom = _readFiniteNumber(json['zoom'], 'zoom');
    final rawRects = json['rects'];
    final rects = <NormalizedRect>[];
    if (rawRects != null) {
      if (rawRects is! List) {
        throw const FormatException('Locator rects must be a list.');
      }
      for (final rawRect in rawRects) {
        if (rawRect is! Map) {
          throw const FormatException('A locator rect must be an object.');
        }
        rects.add(NormalizedRect.fromJson(Map<String, dynamic>.from(rawRect)));
      }
    }
    return PdfLocator(
      page: page,
      offsetX: offsetX,
      offsetY: offsetY,
      zoom: zoom,
      rects: rects,
    );
  }

  /// One-based page number.
  final int page;

  /// Normalized horizontal offset of the visible page top-left.
  final double offsetX;

  /// Normalized vertical offset of the visible page top-left.
  final double offsetY;

  /// Reader zoom factor.
  final double zoom;

  /// Normalized highlight rectangles. Empty for progress and bookmarks.
  final List<NormalizedRect> rects;

  @override
  String get kind => kindValue;

  @override
  int get sortIndex => page;

  PdfLocator copyWith({
    int? page,
    double? offsetX,
    double? offsetY,
    double? zoom,
    List<NormalizedRect>? rects,
  }) {
    return PdfLocator(
      page: page ?? this.page,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      zoom: zoom ?? this.zoom,
      rects: rects ?? this.rects,
    );
  }

  @override
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'kind': kind,
      'page': page,
      'offset_x': offsetX,
      'offset_y': offsetY,
      'zoom': zoom,
      if (rects.isNotEmpty) 'rects': [for (final rect in rects) rect.toJson()],
    };
  }

  @override
  bool operator ==(Object other) {
    if (other is! PdfLocator) return false;
    if (other.page != page ||
        other.offsetX != offsetX ||
        other.offsetY != offsetY ||
        other.zoom != zoom ||
        other.rects.length != rects.length) {
      return false;
    }
    for (var i = 0; i < rects.length; i++) {
      if (other.rects[i] != rects[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(page, offsetX, offsetY, zoom, Object.hashAll(rects));

  @override
  String toString() =>
      'PdfLocator(page: $page, offsetX: $offsetX, offsetY: $offsetY, '
      'zoom: $zoom, rects: ${rects.length})';
}

/// An EPUB position anchored to a canonical EPUB CFI.
class EpubLocator extends ReadingLocator {
  factory EpubLocator({
    required String cfi,
    String? cfiRange,
    required int chapterIndex,
    double scrollOffset = 0,
  }) {
    final validatedCfi = _validateCfi(cfi, 'cfi');
    final validatedRange = cfiRange == null
        ? null
        : _validateCfi(cfiRange, 'cfi_range');
    if (chapterIndex < 0) {
      throw FormatException(
        'chapter_index must be at least 0, got $chapterIndex.',
      );
    }
    if (!scrollOffset.isFinite || scrollOffset < 0) {
      throw const FormatException(
        'scroll_offset must be a finite non-negative number.',
      );
    }
    return EpubLocator._(
      cfi: validatedCfi,
      cfiRange: validatedRange,
      chapterIndex: chapterIndex,
      scrollOffset: scrollOffset,
    );
  }

  const EpubLocator._({
    required this.cfi,
    required this.cfiRange,
    required this.chapterIndex,
    required this.scrollOffset,
  });

  static const String kindValue = 'epub';

  factory EpubLocator.fromJson(Map<String, dynamic> json) {
    final cfi = _validateCfi(json['cfi'], 'cfi');
    final rawRange = json['cfi_range'];
    final cfiRange = rawRange == null
        ? null
        : _validateCfi(rawRange, 'cfi_range');
    final chapterIndex = _readNonNegativeInt(
      json['chapter_index'],
      'chapter_index',
    );
    final scrollOffset = _readNonNegativeFinite(
      json['scroll_offset'],
      'scroll_offset',
    );
    return EpubLocator(
      cfi: cfi,
      cfiRange: cfiRange,
      chapterIndex: chapterIndex,
      scrollOffset: scrollOffset,
    );
  }

  /// Collapsed CFI at the reading position or highlight start.
  final String cfi;

  /// Full CFI range for a highlight, or null for progress and bookmarks.
  final String? cfiRange;

  /// Zero-based spine section index.
  final int chapterIndex;

  /// Scroll offset in CSS pixels. Paginated mode uses 0.
  final double scrollOffset;

  @override
  String get kind => kindValue;

  @override
  int get sortIndex => chapterIndex;

  EpubLocator copyWith({
    String? cfi,
    String? cfiRange,
    bool clearCfiRange = false,
    int? chapterIndex,
    double? scrollOffset,
  }) {
    return EpubLocator(
      cfi: cfi ?? this.cfi,
      cfiRange: clearCfiRange ? null : (cfiRange ?? this.cfiRange),
      chapterIndex: chapterIndex ?? this.chapterIndex,
      scrollOffset: scrollOffset ?? this.scrollOffset,
    );
  }

  @override
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'kind': kind,
      'cfi': cfi,
      if (cfiRange != null) 'cfi_range': cfiRange,
      'chapter_index': chapterIndex,
      'scroll_offset': scrollOffset,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is EpubLocator &&
        other.cfi == cfi &&
        other.cfiRange == cfiRange &&
        other.chapterIndex == chapterIndex &&
        other.scrollOffset == scrollOffset;
  }

  @override
  int get hashCode => Object.hash(cfi, cfiRange, chapterIndex, scrollOffset);

  @override
  String toString() =>
      'EpubLocator(cfi: $cfi, cfiRange: $cfiRange, '
      'chapterIndex: $chapterIndex, scrollOffset: $scrollOffset)';
}

String _validateCfi(Object? value, String field) {
  if (value is! String || value.isEmpty) {
    throw FormatException('$field must be a non-empty EPUB CFI.');
  }
  if (!value.startsWith('epubcfi(') || !value.endsWith(')')) {
    throw FormatException(
      '$field must start with "epubcfi(" and end with ")".',
    );
  }
  if (value.length <= 'epubcfi()'.length) {
    throw FormatException('$field must contain a CFI path.');
  }
  return value;
}

double _readNonNegativeFinite(Object? value, String field) {
  if (value is num && value.isFinite && value >= 0) return value.toDouble();
  throw FormatException('$field must be a finite non-negative number.');
}

int _readNonNegativeInt(Object? value, String field) {
  if (value is int && value >= 0) return value;
  if (value is num && value.isFinite && value == value.roundToDouble()) {
    final integer = value.toInt();
    if (integer >= 0) return integer;
  }
  throw FormatException('$field must be a non-negative integer.');
}

double _readFiniteNumber(Object? value, String field) {
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('$field must be a finite number.');
}

int _readPositiveInt(Object? value, String field) {
  if (value is int) {
    if (value < 1) {
      throw FormatException('$field must be at least 1.');
    }
    return value;
  }
  if (value is num && value.isFinite && value == value.roundToDouble()) {
    final integer = value.toInt();
    if (integer < 1) {
      throw FormatException('$field must be at least 1.');
    }
    return integer;
  }
  throw FormatException('$field must be a positive integer.');
}
