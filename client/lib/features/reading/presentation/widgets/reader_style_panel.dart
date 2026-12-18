import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/reader_preferences.dart';

/// Style controls for EPUB typography, margins and reading themes.
class ReaderStylePanel extends StatelessWidget {
  const ReaderStylePanel({
    super.key,
    required this.preferences,
    required this.onChanged,
  });

  final ReaderPreferences preferences;
  final ValueChanged<ReaderPreferences> onChanged;

  static double _stepLineHeight(double value, double delta) {
    final next = ((value + delta) * 100).round() / 100;
    return next.clamp(
      ReaderPreferences.minLineHeight,
      ReaderPreferences.maxLineHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;

    final canDecreaseFont =
        preferences.fontSize > ReaderPreferences.minFontSize;
    final canIncreaseFont =
        preferences.fontSize < ReaderPreferences.maxFontSize;
    final canDecreaseLine =
        preferences.lineHeight > ReaderPreferences.minLineHeight + 1e-9;
    final canIncreaseLine =
        preferences.lineHeight < ReaderPreferences.maxLineHeight - 1e-9;

    Widget sectionLabel(String label) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.space4),
        child: Text(
          label,
          style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
        ),
      );
    }

    Widget choice({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback? onTap,
      Widget? avatar,
    }) {
      return ChoiceChip(
        key: key,
        selected: selected,
        showCheckmark: false,
        avatar: avatar,
        backgroundColor: Colors.transparent,
        selectedColor: foreground.withValues(alpha: 0.16),
        side: BorderSide(
          color: selected ? foreground : outline,
          width: AppBorders.width,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        label: Text(label),
        labelStyle: AppTypography.small.copyWith(
          color: foreground,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
        onSelected: onTap == null ? null : (_) => onTap(),
      );
    }

    return SingleChildScrollView(
      key: const ValueKey('style-panel'),
      padding: const EdgeInsets.all(AppSpacing.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionLabel('FONT SIZE'),
          Row(
            children: [
              IconButton(
                key: const ValueKey('style-font-decrease'),
                tooltip: 'Decrease font size',
                onPressed: canDecreaseFont
                    ? () => onChanged(
                        preferences.copyWith(
                          fontSize: preferences.fontSize - 1,
                        ),
                      )
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '${preferences.fontSize.round()} px',
                    key: const ValueKey('style-font-size'),
                    style: AppTypography.small.copyWith(color: foreground),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('style-font-increase'),
                tooltip: 'Increase font size',
                onPressed: canIncreaseFont
                    ? () => onChanged(
                        preferences.copyWith(
                          fontSize: preferences.fontSize + 1,
                        ),
                      )
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          sectionLabel('LINE HEIGHT'),
          Row(
            children: [
              IconButton(
                key: const ValueKey('style-line-decrease'),
                tooltip: 'Decrease line height',
                onPressed: canDecreaseLine
                    ? () => onChanged(
                        preferences.copyWith(
                          lineHeight: _stepLineHeight(
                            preferences.lineHeight,
                            -0.05,
                          ),
                        ),
                      )
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    preferences.lineHeight.toStringAsFixed(2),
                    key: const ValueKey('style-line-height'),
                    style: AppTypography.small.copyWith(color: foreground),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('style-line-increase'),
                tooltip: 'Increase line height',
                onPressed: canIncreaseLine
                    ? () => onChanged(
                        preferences.copyWith(
                          lineHeight: _stepLineHeight(
                            preferences.lineHeight,
                            0.05,
                          ),
                        ),
                      )
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          sectionLabel('MARGIN'),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space4,
            children: [
              for (final margin in ReaderMargin.values)
                choice(
                  key: ValueKey('style-margin-${margin.wireValue}'),
                  label: margin.label,
                  selected: preferences.margin == margin,
                  onTap: () => onChanged(preferences.copyWith(margin: margin)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          sectionLabel('THEME'),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space4,
            children: [
              for (final option in ReaderTheme.values)
                choice(
                  key: ValueKey('style-theme-${option.wireValue}'),
                  label: option.label,
                  selected: preferences.theme == option,
                  avatar: Container(
                    key: ValueKey('style-theme-swatch-${option.wireValue}'),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: option.palette.background,
                      border: Border.all(
                        color: option.palette.line,
                        width: AppBorders.width,
                      ),
                    ),
                  ),
                  onTap: () => onChanged(preferences.copyWith(theme: option)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
