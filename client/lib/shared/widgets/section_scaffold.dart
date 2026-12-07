import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

class SectionScaffold extends StatelessWidget {
  const SectionScaffold({
    super.key,
    required this.index,
    required this.title,
    required this.description,
    required this.child,
  });

  final String index;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(
          isCompact ? AppSpacing.space16 : AppSpacing.space32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  index,
                  style: AppTypography.meta.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(width: AppSpacing.space12),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.h1.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.space12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                description,
                style: AppTypography.body.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.space24),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: theme.colorScheme.outline,
                    width: AppBorders.width,
                  ),
                ),
                child: SizedBox.expand(
                  child: SingleChildScrollView(child: child),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
