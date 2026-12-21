import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../reading/data/reader_repository.dart';
import '../../domain/library_book.dart';
import 'book_cover.dart';

/// A one-column shelf row used below 720 logical pixels.
class LibraryBookRow extends ConsumerWidget {
  const LibraryBookRow({super.key, required this.book, this.onTap});

  final LibraryBook book;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';

    return Semantics(
      button: onTap != null,
      label: _semanticLabel(book, percentLabel),
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 112),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space16,
                vertical: AppSpacing.space12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    height: 108,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        BookCover(
                          title: book.title,
                          author: book.authorLine,
                          coverPath: book.coverPath,
                          seed: book.id,
                        ),
                        Positioned(
                          top: AppSpacing.space8,
                          right: AppSpacing.space8,
                          child: Text(
                            book.format.label,
                            key: ValueKey('book-format-${book.id}'),
                            style: AppTypography.meta.copyWith(
                              color: AppColors.paper,
                              fontSize: 8,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bookTitle.copyWith(
                            color: foreground,
                          ),
                        ),
                        if (book.subtitle != null &&
                            book.subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.space4),
                          Text(
                            book.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.small.copyWith(color: muted),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.space4),
                        Text(
                          book.authorLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.small.copyWith(color: muted),
                        ),
                        const SizedBox(height: AppSpacing.space12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                book.status.label.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.meta.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                            Text(
                              percentLabel,
                              key: ValueKey('book-progress-percent-${book.id}'),
                              style: AppTypography.small.copyWith(
                                color: foreground,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.space8),
                        LinearProgressIndicator(
                          key: ValueKey('book-progress-bar-${book.id}'),
                          value: percent,
                          minHeight: 2,
                          backgroundColor: outline,
                          valueColor: AlwaysStoppedAnimation(foreground),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A grid card used at 720 logical pixels and wider.
class LibraryBookGridCard extends ConsumerWidget {
  const LibraryBookGridCard({super.key, required this.book, this.onTap});

  final LibraryBook book;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';

    return Semantics(
      button: onTap != null,
      label: _semanticLabel(book, percentLabel),
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        BookCover(
                          title: book.title,
                          author: book.authorLine,
                          coverPath: book.coverPath,
                          seed: book.id,
                        ),
                        Positioned(
                          top: AppSpacing.space8,
                          right: AppSpacing.space8,
                          child: Text(
                            book.format.label,
                            key: ValueKey('book-format-${book.id}'),
                            style: AppTypography.meta.copyWith(
                              color: AppColors.paper,
                              fontSize: 8,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.space12),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bookTitle.copyWith(
                    color: foreground,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: AppSpacing.space4),
                Text(
                  book.authorLine.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.meta.copyWith(
                    color: muted,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: AppSpacing.space8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        book.status.label.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(color: muted),
                      ),
                    ),
                    Text(
                      percentLabel,
                      key: ValueKey('book-progress-percent-${book.id}'),
                      style: AppTypography.meta.copyWith(color: foreground),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space4),
                LinearProgressIndicator(
                  key: ValueKey('book-progress-bar-${book.id}'),
                  value: percent,
                  minHeight: 2,
                  backgroundColor: outline,
                  valueColor: AlwaysStoppedAnimation(foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _semanticLabel(LibraryBook book, String percent) {
  return '${book.title}, ${book.authorLine}, '
      '${book.format.label}, ${book.status.label}, $percent read';
}
