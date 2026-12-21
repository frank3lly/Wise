import 'package:material_ui/material_ui.dart';

import '../../design/brand_marks.dart';
import '../../design/sisyphus_motifs.dart';
import '../../design/tokens.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.eyebrow = 'EMPTY',
    required this.title,
    required this.message,
    this.footnote,
    this.showMark = true,
  });

  final String eyebrow;
  final String title;
  final String message;
  final String? footnote;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final hasFootnote = footnote != null && footnote!.trim().isNotEmpty;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        const Positioned.fill(child: SlopePatternBackdrop()),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.space24),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showMark) ...[
                    const WiseStencilMark(size: 56),
                    const SizedBox(height: AppSpacing.space16),
                  ],
                  if (eyebrow.trim().isNotEmpty) ...[
                    Text(
                      eyebrow,
                      style: AppTypography.meta.copyWith(
                        color: muted,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space16),
                  ],
                  Text(
                    title,
                    style: AppTypography.h1.copyWith(color: foreground),
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    message,
                    style: AppTypography.body.copyWith(color: muted),
                  ),
                  if (hasFootnote) ...[
                    const SizedBox(height: AppSpacing.space32),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: AppSpacing.space32,
                          height: AppBorders.width,
                          margin: const EdgeInsets.only(top: AppSpacing.space8),
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(width: AppSpacing.space12),
                        Expanded(
                          child: Text(
                            footnote!.trim(),
                            style: AppTypography.small.copyWith(color: muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
