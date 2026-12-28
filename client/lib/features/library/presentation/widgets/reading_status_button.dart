import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/reading_status.dart';
import '../../domain/reading_status_filter.dart';

/// Representative icon for a stored reading status.
WiseIcons readingStatusIcon(ReadingStatus status) {
  return switch (status) {
    ReadingStatus.toRead => WiseIcons.bookmark,
    ReadingStatus.reading => WiseIcons.reading,
    ReadingStatus.finished => WiseIcons.checkCircle,
    ReadingStatus.paused => WiseIcons.pause,
    ReadingStatus.abandoned => WiseIcons.archive,
  };
}

/// Representative icon for a library status filter.
WiseIcons readingStatusFilterIcon(ReadingStatusFilter filter) {
  if (filter == ReadingStatusFilter.all) return WiseIcons.all;
  return readingStatusIcon(filter.status!);
}

/// Compact circular icon button used for reading status filters and controls.
class ReadingStatusCircleButton extends StatelessWidget {
  const ReadingStatusCircleButton({
    super.key,
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.size = 36,
  });

  final Key buttonKey;
  final WiseIcons icon;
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
              child: WiseIcon(
                icon,
                size: size * 0.52,
                color: selected ? theme.scaffoldBackgroundColor : muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
