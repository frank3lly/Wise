import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.message,
    required this.footnote,
  });

  final String eyebrow;
  final String title;
  final String message;
  final String footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: AppTypography.meta.copyWith(
                  color: muted,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: AppSpacing.space24),
              Text(title, style: AppTypography.h1.copyWith(color: foreground)),
              const SizedBox(height: AppSpacing.space12),
              Text(message, style: AppTypography.body.copyWith(color: muted)),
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
                      footnote,
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
