import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

class SectionScaffold extends StatelessWidget {
  const SectionScaffold({
    super.key,
    this.index,
    required this.title,
    this.description,
    required this.child,
    this.actions = const [],
    this.aside,
    this.scrollable = true,
  });

  /// Retained for source compatibility. Section indices are never rendered.
  final String? index;
  final String title;
  final String? description;
  final Widget child;

  /// Optional controls shown beside the page title.
  final List<Widget> actions;

  /// Optional terse live local metrics shown beside the title on wide screens.
  final Widget? aside;

  /// Whether the content is wrapped in a scroll view.
  ///
  /// Screens with their own lazy scrolling pass false.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;
    final note = description?.trim();
    final hasDescription = note != null && note.isNotEmpty;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isCompact ? AppSpacing.space16 : AppSpacing.space32,
          isCompact ? AppSpacing.space16 : AppSpacing.space24,
          isCompact ? AppSpacing.space16 : AppSpacing.space32,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    key: ValueKey('section-title-${title.toLowerCase()}'),
                    style: AppTypography.h1.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontSize: isCompact ? 32 : 40,
                      height: 1.0,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -1.4,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!isCompact && aside != null) ...[
                  const SizedBox(width: AppSpacing.space24),
                  aside!,
                ],
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.space12),
                  ...actions,
                ],
              ],
            ),
            if (hasDescription) ...[
              const SizedBox(height: AppSpacing.space12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(
                  note,
                  style: AppTypography.body.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.space16),
            Divider(
              height: AppBorders.width,
              thickness: AppBorders.width,
              color: theme.colorScheme.outline,
            ),
            Expanded(
              child: scrollable ? SingleChildScrollView(child: child) : child,
            ),
          ],
        ),
      ),
    );
  }
}
