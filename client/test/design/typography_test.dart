import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/tokens.dart';

void main() {
  test('the theme uses IBM Plex Mono for application chrome', () {
    for (final theme in [AppTheme.dark, AppTheme.light]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, 'IBMPlexMono');
      expect(theme.textTheme.labelSmall?.fontFamily, 'IBMPlexMono');
    }
  });

  test('book titles use Literata and the reading family is available', () {
    expect(AppTypography.bookTitle.fontFamily, 'Literata');
    expect(AppTypography.readingFamily, 'Literata');
    expect(AppTypography.bookTitle.fontSize, inInclusiveRange(18, 20));
    expect(AppTypography.bookTitle.fontWeight, FontWeight.w400);
  });
}
