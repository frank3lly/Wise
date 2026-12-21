import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/reader_preferences.dart';

/// Visual Night/Light/Sepia preview cards shared by Style and Settings.
class ReaderThemePicker extends StatelessWidget {
  const ReaderThemePicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'style-theme',
  });

  final ReaderTheme selected;
  final ValueChanged<ReaderTheme> onSelected;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;

    return Row(
      children: [
        for (var index = 0; index < ReaderTheme.values.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Builder(
              builder: (context) {
                final option = ReaderTheme.values[index];
                final isSelected = option == selected;
                final palette = option.palette;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: '${option.label} theme',
                  child: Material(
                    color: isSelected ? foreground : Colors.transparent,
                    child: InkWell(
                      key: ValueKey('$keyPrefix-${option.wireValue}'),
                      onTap: () => onSelected(option),
                      child: Container(
                        height: 74,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: isSelected ? foreground : outline,
                            width: AppBorders.width,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Container(
                                key: ValueKey(
                                  '$keyPrefix-swatch-${option.wireValue}',
                                ),
                                color: palette.background,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.space8,
                                  vertical: AppSpacing.space8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _PreviewLine(
                                      color: palette.text,
                                      widthFactor: 0.72,
                                    ),
                                    const SizedBox(height: 4),
                                    _PreviewLine(
                                      color: palette.text,
                                      widthFactor: 0.9,
                                    ),
                                    const SizedBox(height: 4),
                                    _PreviewLine(
                                      color: palette.muted,
                                      widthFactor: 0.54,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Container(
                              height: 22,
                              alignment: Alignment.center,
                              color: isSelected
                                  ? foreground
                                  : theme.scaffoldBackgroundColor,
                              child: Text(
                                option.label.toUpperCase(),
                                style: AppTypography.micro.copyWith(
                                  color: isSelected
                                      ? theme.scaffoldBackgroundColor
                                      : muted,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({required this.color, required this.widthFactor});

  final Color color;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(height: 1.5, color: color),
    );
  }
}
