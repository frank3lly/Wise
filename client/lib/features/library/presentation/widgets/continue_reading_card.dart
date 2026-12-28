import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/sisyphus_motifs.dart';
import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../../reading/data/reader_repository.dart';
import '../../../reading/domain/reading_locator.dart';
import '../../domain/book_format.dart';
import '../../domain/library_book.dart';
import 'book_cover.dart';

/// Shared Continue Reading hero card for Library and Reading desk.
class ContinueReadingCard extends ConsumerWidget {
  const ContinueReadingCard({
    super.key,
    required this.book,
    this.keyPrefix = 'reading',
    this.buttonLabel = 'Continue reading',
    this.buttonKey,
    this.cardKey,
  });

  final LibraryBook book;
  final String keyPrefix;
  final String buttonLabel;
  final Key? buttonKey;
  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';
    final locator = progress?.locator;
    final pageLine = locator is PdfLocator && book.pageCount != null
        ? 'Page ${locator.page} of ${book.pageCount}'
        : null;
    final isEpub = book.format == BookFormat.epub;

    return Container(
      key: cardKey ?? ValueKey('$keyPrefix-continue-card'),
      padding: const EdgeInsets.all(AppSpacing.space12),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 520;
          final coverWidth = wide ? 104.0 : 58.0;
          final cover = SizedBox(
            width: coverWidth,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: BookCover(
                title: book.title,
                author: book.authorLine,
                coverPath: book.coverPath,
                seed: book.id,
              ),
            ),
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'CONTINUE READING / $percentLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.meta.copyWith(
                  color: muted,
                  fontSize: wide ? 10 : 9,
                  letterSpacing: wide ? 1.4 : 0.7,
                ),
              ),
              SizedBox(height: wide ? AppSpacing.space8 : 6),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bookTitle.copyWith(
                  fontSize: wide ? 26 : 18,
                  color: foreground,
                ),
              ),
              const SizedBox(height: AppSpacing.space4),
              Text(
                book.authorLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (wide ? AppTypography.small : AppTypography.meta)
                    .copyWith(color: muted),
              ),
              SizedBox(height: wide ? AppSpacing.space16 : AppSpacing.space8),
              SlopeProgressBar(
                key: ValueKey('$keyPrefix-progress-bar'),
                progress: percent,
                height: wide ? 26 : 20,
              ),
              SizedBox(height: wide ? AppSpacing.space8 : AppSpacing.space4),
              Row(
                children: [
                  Text(
                    percentLabel,
                    key: ValueKey('$keyPrefix-progress-percent'),
                    style: AppTypography.small.copyWith(color: foreground),
                  ),
                  const Spacer(),
                  if (pageLine != null)
                    Flexible(
                      child: Text(
                        pageLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.small.copyWith(color: muted),
                      ),
                    )
                  else if (isEpub)
                    Text(
                      book.format.label,
                      key: ValueKey('$keyPrefix-format-label'),
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                ],
              ),
              SizedBox(height: wide ? AppSpacing.space16 : AppSpacing.space8),
              FilledButton.icon(
                key: buttonKey ?? ValueKey('$keyPrefix-continue'),
                onPressed: () =>
                    GoRouter.of(context).push('/reader/${book.id}'),
                icon: const WiseIcon(WiseIcons.arrowRight, size: 16),
                label: Text(buttonLabel),
                style: FilledButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  backgroundColor: AppColors.paper,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.none),
                    ),
                  ),
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space12,
                  ),
                  textStyle: AppTypography.small,
                ),
              ),
            ],
          );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              SizedBox(width: wide ? AppSpacing.space16 : AppSpacing.space12),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }
}

class CompactContinueReadingCard extends ConsumerWidget {
  const CompactContinueReadingCard({super.key, required this.book});

  final LibraryBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';

    return Container(
      key: const ValueKey('library-continue-card'),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('library-continue-compact'),
          onTap: () => GoRouter.of(context).push('/reader/${book.id}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.space12,
              vertical: AppSpacing.space8,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 36,
                  child: BookCover(
                    title: book.title,
                    author: book.authorLine,
                    coverPath: book.coverPath,
                    seed: book.id,
                  ),
                ),
                const SizedBox(width: AppSpacing.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'CONTINUE READING',
                        style: AppTypography.micro.copyWith(
                          color: muted,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bookTitle.copyWith(
                          fontSize: 16,
                          color: foreground,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.space8),
                SizedBox(
                  width: 64,
                  child: SlopeProgressBar(
                    key: const ValueKey('library-progress-bar'),
                    progress: percent,
                    height: 18,
                  ),
                ),
                const SizedBox(width: AppSpacing.space4),
                Text(
                  percentLabel,
                  key: const ValueKey('library-progress-percent'),
                  style: AppTypography.small.copyWith(color: foreground),
                ),
                const SizedBox(width: AppSpacing.space8),
                WiseIcon(WiseIcons.arrowRight, size: 16, color: foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
