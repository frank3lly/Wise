import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../domain/highlight.dart';

/// Maps a stored highlight colour to the shared design colour.
Color highlightColorFor(HighlightColor color) {
  return switch (color) {
    HighlightColor.yellow => AppColors.highlightYellow,
    HighlightColor.green => AppColors.highlightGreen,
    HighlightColor.blue => AppColors.highlightBlue,
    HighlightColor.pink => AppColors.highlightPink,
    HighlightColor.red => AppColors.highlightRed,
  };
}
