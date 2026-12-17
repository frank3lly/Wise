import 'dart:ui';

/// Margin presets exposed by the EPUB readingsurface.
enum ReaderMargin {
  narrow('narrow', 'Narrow'),
  standard('standard', 'Standard'),
  wide('wide', 'Wide');

  const ReaderMargin(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ReaderMargin fromWire(String value) {
    for (final margin in values) {
      if (margin.wireValue == value) return margin;
    }
    throw ArgumentError.value(value, 'value', 'Unknown reader margin');
  }
}

/// Reading surfaces available for EPUB book content.
enum ReaderTheme {
  night('night', 'Night'),
  light('light', 'Light'),
  sepia('sepia', 'Sepia');

  const ReaderTheme(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ReaderTheme fromWire(String value) {
    for (final theme in values) {
      if (theme.wireValue == value) return theme;
    }
    throw ArgumentError.value(value, 'value', 'Unknown reader theme');
  }

  ReaderThemePalette get palette => switch (this) {
    ReaderTheme.night => ReaderThemePalette.night,
    ReaderTheme.light => ReaderThemePalette.light,
    ReaderTheme.sepia => ReaderThemePalette.sepia,
  };
}

/// Colours for one reading surface. Values match the design theme tokens.
class ReaderThemePalette {
  const ReaderThemePalette({
    required this.background,
    required this.text,
    required this.muted,
    required this.line,
    required this.link,
  });

  final Color background;
  final Color text;
  final Color muted;
  final Color line;
  final Color link;

  String get backgroundHex => _hex(background);
  String get textHex => _hex(text);
  String get mutedHex => _hex(muted);
  String get lineHex => _hex(line);
  String get linkHex => _hex(link);

  static const ReaderThemePalette night = ReaderThemePalette(
    background: Color(0xFF0A0A0A),
    text: Color(0xFFE8E4D8),
    muted: Color(0xFF8A8A8A),
    line: Color(0xFF262626),
    link: Color(0xFF8A8A8A),
  );

  static const ReaderThemePalette light = ReaderThemePalette(
    background: Color(0xFFFFFFFF),
    text: Color(0xFF111111),
    muted: Color(0xFF6F6F6F),
    line: Color(0xFFD8D8D8),
    link: Color(0xFF6F6F6F),
  );

  static const ReaderThemePalette sepia = ReaderThemePalette(
    background: Color(0xFFF3E9D6),
    text: Color(0xFF2A2118),
    muted: Color(0xFF7B6A54),
    line: Color(0xFFD8C7AA),
    link: Color(0xFF7B6A54),
  );

  static String _hex(Color color) {
    final value = color.toARGB32() & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}

/// Persisted EPUB typography and theme preferences.
class ReaderPreferences {
  factory ReaderPreferences({
    double fontSize = defaultFontSize,
    double lineHeight = defaultLineHeight,
    ReaderMargin margin = ReaderMargin.standard,
    ReaderTheme theme = ReaderTheme.night,
  }) {
    if (!fontSize.isFinite || fontSize < 14 || fontSize > 28) {
      throw ArgumentError.value(
        fontSize,
        'fontSize',
        'Font size must be between 14 and 28 pixels.',
      );
    }
    if (!lineHeight.isFinite || lineHeight < 1.3 || lineHeight > 2.2) {
      throw ArgumentError.value(
        lineHeight,
        'lineHeight',
        'Line height must be between 1.3 and 2.2.',
      );
    }
    return ReaderPreferences._(
      fontSize: fontSize,
      lineHeight: lineHeight,
      margin: margin,
      theme: theme,
    );
  }

  const ReaderPreferences._({
    required this.fontSize,
    required this.lineHeight,
    required this.margin,
    required this.theme,
  });

  static const double defaultFontSize = 19;
  static const double defaultLineHeight = 1.85;
  static const double minFontSize = 14;
  static const double maxFontSize = 28;
  static const double minLineHeight = 1.3;
  static const double maxLineHeight = 2.2;

  static const ReaderPreferences defaults = ReaderPreferences._(
    fontSize: defaultFontSize,
    lineHeight: defaultLineHeight,
    margin: ReaderMargin.standard,
    theme: ReaderTheme.night,
  );

  final double fontSize;
  final double lineHeight;
  final ReaderMargin margin;
  final ReaderTheme theme;

  ReaderPreferences copyWith({
    double? fontSize,
    double? lineHeight,
    ReaderMargin? margin,
    ReaderTheme? theme,
  }) {
    return ReaderPreferences(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      margin: margin ?? this.margin,
      theme: theme ?? this.theme,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReaderPreferences &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.margin == margin &&
        other.theme == theme;
  }

  @override
  int get hashCode => Object.hash(fontSize, lineHeight, margin, theme);

  @override
  String toString() =>
      'ReaderPreferences(fontSize: $fontSize, lineHeight: $lineHeight, '
      'margin: ${margin.wireValue}, theme: ${theme.wireValue})';
}
