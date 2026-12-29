import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/sisyphus_motifs.dart';
import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../../reading/data/reader_repository.dart';
import '../../../reading/domain/reading_locator.dart';
import '../../../reading/domain/reading_progress.dart';
import '../../domain/book_format.dart';
import '../../domain/library_book.dart';
import 'book_cover.dart';

/// Shared Continue Reading hero card for the Library screen.
class ContinueReadingCard extends ConsumerWidget {
  const ContinueReadingCard({
    super.key,
    required this.book,
    this.keyPrefix = 'reading',
    this.buttonLabel = 'Continue reading',
    this.buttonKey,
    this.cardKey,
    this.embedded = false,
  });

  final LibraryBook book;
  final String keyPrefix;
  final String buttonLabel;
  final Key? buttonKey;
  final Key? cardKey;

  /// When true, the shared outer frame is supplied by the parent.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final body = _ContinueReadingBody(
      book: book,
      progress: progress,
      keyPrefix: keyPrefix,
      buttonLabel: buttonLabel,
      buttonKey: buttonKey,
    );
    if (embedded) return body;

    final theme = Theme.of(context);
    return Container(
      key: cardKey ?? ValueKey('$keyPrefix-continue-card'),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: body,
    );
  }
}

class _ContinueReadingBody extends StatelessWidget {
  const _ContinueReadingBody({
    required this.book,
    required this.progress,
    required this.keyPrefix,
    required this.buttonLabel,
    required this.buttonKey,
  });

  final LibraryBook book;
  final ReadingProgress? progress;
  final String keyPrefix;
  final String buttonLabel;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';
    final locator = progress?.locator;
    final pageLine = locator is PdfLocator && book.pageCount != null
        ? 'Page ${locator.page} of ${book.pageCount}'
        : null;
    final isEpub = book.format == BookFormat.epub;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        final padding = EdgeInsets.all(
          wide ? AppSpacing.space12 : AppSpacing.space8,
        );
        final coverWidth = wide ? 64.0 : 40.0;
        final titleStyle = AppTypography.bookTitle.copyWith(
          fontSize: wide ? 21 : 16,
          height: wide ? 1.2 : 1.12,
          color: foreground,
        );
        final detailStyle = (wide ? AppTypography.small : AppTypography.meta)
            .copyWith(
              color: muted,
              fontSize: wide ? 11 : 9,
              letterSpacing: wide ? 0.4 : 0.2,
              height: 1.2,
            );
        final percentStyle = (wide ? AppTypography.small : AppTypography.meta)
            .copyWith(
              color: foreground,
              fontSize: wide ? 12 : 10,
              letterSpacing: wide ? 0.4 : 0.2,
              height: 1.2,
            );
        final barWidth = wide ? 200.0 : 130.0;
        final barHeight = wide ? 18.0 : 15.0;

        return Padding(
          padding: padding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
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
              ),
              SizedBox(width: wide ? AppSpacing.space16 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
                    SizedBox(height: wide ? 8 : 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: barWidth,
                                      ),
                                      child: SizedBox(
                                        height: barHeight,
                                        child: SlopeProgressBar(
                                          key: ValueKey(
                                            '$keyPrefix-progress-bar',
                                          ),
                                          progress: percent,
                                          height: barHeight,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.space8),
                                  Text(
                                    percentLabel,
                                    key: ValueKey(
                                      '$keyPrefix-progress-percent',
                                    ),
                                    style: percentStyle,
                                  ),
                                ],
                              ),
                              if (pageLine != null || isEpub) ...[
                                const SizedBox(height: 2),
                                if (pageLine != null)
                                  Text(
                                    pageLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: detailStyle,
                                  )
                                else
                                  Text(
                                    book.format.label,
                                    key: ValueKey('$keyPrefix-format-label'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: detailStyle,
                                  ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.space8),
                        FilledButton.icon(
                          key: buttonKey ?? ValueKey('$keyPrefix-continue'),
                          onPressed: () =>
                              GoRouter.of(context).push('/reader/${book.id}'),
                          icon: const WiseIcon(WiseIcons.arrowRight, size: 14),
                          label: Text(
                            buttonLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            foregroundColor: AppColors.ink,
                            backgroundColor: AppColors.paper,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(AppRadii.none),
                              ),
                            ),
                            minimumSize: Size(48, wide ? 40 : 32),
                            padding: EdgeInsets.symmetric(
                              horizontal: wide
                                  ? AppSpacing.space12
                                  : AppSpacing.space8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: AppTypography.small.copyWith(
                              fontSize: wide ? 12 : 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The compact inline version of the Continue Reading hero.
class CompactContinueReadingCard extends ConsumerWidget {
  const CompactContinueReadingCard({
    super.key,
    required this.book,
    this.keyPrefix = 'library',
    this.cardKey,
    this.embedded = false,
  });

  final LibraryBook book;
  final String keyPrefix;
  final Key? cardKey;

  /// When true, the shared outer frame is supplied by the parent.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';

    final body = Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('$keyPrefix-continue-compact'),
        onTap: () => GoRouter.of(context).push('/reader/${book.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space8,
            vertical: 3,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 27,
                child: BookCover(
                  title: book.title,
                  author: book.authorLine,
                  coverPath: book.coverPath,
                  seed: book.id,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bookTitle.copyWith(
                        fontSize: 13,
                        height: 1.2,
                        color: foreground,
                      ),
                    ),
                    const SizedBox(height: 1),
                    SizedBox(
                      height: 14,
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 104,
                                ),
                                child: SlopeProgressBar(
                                  key: ValueKey('$keyPrefix-progress-bar'),
                                  progress: percent,
                                  height: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            percentLabel,
                            key: ValueKey('$keyPrefix-progress-percent'),
                            style: AppTypography.meta.copyWith(
                              color: foreground,
                              fontSize: 9,
                              letterSpacing: 0.4,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              WiseIcon(WiseIcons.arrowRight, size: 14, color: foreground),
            ],
          ),
        ),
      ),
    );
    if (embedded) return body;

    return Container(
      key: cardKey ?? ValueKey('$keyPrefix-continue-card'),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: body,
    );
  }
}
