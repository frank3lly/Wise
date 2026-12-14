import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/library_book.dart';
import 'book_cover.dart';

/// A one-column shelf row used below 720 logical pixels.
class LibraryBookRow extends StatelessWidget {
  const LibraryBookRow({super.key, required this.book, this.onTap});

  final LibraryBook book;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Semantics(
      button: onTap != null,
      label: _semanticLabel(book),
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space16,
                vertical: AppSpacing.space12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    height: 96,
                    child: BookCover(
                      title: book.title,
                      author: book.authorLine,
                      coverPath: book.coverPath,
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
                        const SizedBox(height: AppSpacing.space8),
                        Text(
                          book.authorLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.small.copyWith(color: muted),
                        ),
                        const SizedBox(height: AppSpacing.space8),
                        Text(
                          '${book.format.label}  /  ${book.status.label.toUpperCase()}',
                          style: AppTypography.meta.copyWith(color: muted),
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
class LibraryBookGridCard extends StatelessWidget {
  const LibraryBookGridCard({super.key, required this.book, this.onTap});

  final LibraryBook book;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Semantics(
      button: onTap != null,
      label: _semanticLabel(book),
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: outline,
                  width: AppBorders.width,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SizedBox(
                      width: double.infinity,
                      child: BookCover(
                        title: book.title,
                        author: book.authorLine,
                        coverPath: book.coverPath,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.space8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bookTitle.copyWith(
                            color: foreground,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.space4),
                        Text(
                          book.authorLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.small.copyWith(color: muted),
                        ),
                        const SizedBox(height: AppSpacing.space4),
                        Text(
                          '${book.format.label}  /  ${book.status.label.toUpperCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.meta.copyWith(color: muted),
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

String _semanticLabel(LibraryBook book) {
  return '${book.title}, ${book.authorLine}, '
      '${book.format.label}, ${book.status.label}';
}
