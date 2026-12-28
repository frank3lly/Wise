import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/reading_status.dart';
import '../../domain/reading_status_filter.dart';

/// Representative glyph for a stored reading status.
///
/// The All, To read and Reading glyphs keep the previous Material icons;
/// the other statuses use the custom set.
Widget readingStatusIcon(
  ReadingStatus status, {
  required double size,
  required Color color,
}) {
  return switch (status) {
    ReadingStatus.toRead => Icon(
      Icons.bookmark_border,
      size: size,
      color: color,
    ),
    ReadingStatus.reading => Icon(
      Icons.menu_book_outlined,
      size: size,
      color: color,
    ),
    ReadingStatus.finished => WiseIcon(
      WiseIcons.checkCircle,
      size: size,
      color: color,
    ),
    ReadingStatus.paused => WiseIcon(WiseIcons.pause, size: size, color: color),
    ReadingStatus.abandoned => WiseIcon(
      WiseIcons.archive,
      size: size,
      color: color,
    ),
  };
}

/// Representative custom glyph for a library status filter.
Widget readingStatusFilterIcon(
  ReadingStatusFilter filter, {
  required double size,
  required Color color,
}) {
  final icon = switch (filter) {
    ReadingStatusFilter.all => WiseIcons.all,
    ReadingStatusFilter.toRead => WiseIcons.bookmark,
    ReadingStatusFilter.reading => WiseIcons.reading,
    ReadingStatusFilter.finished => WiseIcons.checkCircle,
    ReadingStatusFilter.paused => WiseIcons.pause,
    ReadingStatusFilter.abandoned => WiseIcons.archive,
  };
  return WiseIcon(icon, size: size, color: color);
}

/// Compact circular icon button used for reading status filters and controls.
class ReadingStatusCircleButton extends StatelessWidget {
  const ReadingStatusCircleButton({
    super.key,
    required this.buttonKey,
    required this.iconBuilder,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.size = 36,
  });

  final Key buttonKey;
  final Widget Function(double size, Color color) iconBuilder;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? foreground : Colors.transparent,
          shape: CircleBorder(
            side: BorderSide(
              color: selected ? foreground : outline,
              width: AppBorders.width,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            onTap: enabled ? onTap : null,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: size,
              height: size,
              child: Center(
                child: iconBuilder(
                  size * 0.52,
                  selected ? theme.scaffoldBackgroundColor : muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
