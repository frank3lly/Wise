import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../../library/data/library_providers.dart';
import '../../library/domain/book_format.dart';
import '../../library/domain/library_book.dart';
import '../../library/presentation/widgets/book_cover.dart';
import '../data/reader_repository.dart';
import '../domain/reading_locator.dart';

class ReadingScreen extends ConsumerWidget {
  const ReadingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastOpened = ref.watch(lastOpenedBookProvider);

    return SectionScaffold(
      index: '02',
      title: 'Reading',
      description:
          'The last opened book picks up exactly where you stopped, even '
          'without a connection.',
      child: lastOpened.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.space32),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        ),
        error: (error, stackTrace) => _ReadingMessage(
          title: 'The reading desk could not be loaded.',
          message: 'Try again from the library.',
          onLibrary: () => GoRouter.of(context).go('/library'),
        ),
        data: (book) {
          if (book == null) return _ReadingEmpty();
          if (book.format != BookFormat.pdf) {
            return _UnsupportedBook(book: book);
          }
          return _ContinueCard(book: book);
        },
      ),
    );
  }
}

class _ReadingEmpty extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const EmptyState(
          eyebrow: 'DESK / EMPTY',
          title: 'Nothing open.',
          message:
              'The book you are reading will wait here, with its position, '
              'bookmarks and notes ready to resume on this device.',
          footnote: 'Open a PDF from the library to begin.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space24,
            0,
            AppSpacing.space24,
            AppSpacing.space24,
          ),
          child: OutlinedButton.icon(
            key: const ValueKey('reading-go-library'),
            onPressed: () => GoRouter.of(context).go('/library'),
            icon: const Icon(Icons.library_books_outlined, size: 16),
            label: const Text('Go to the library'),
            style: OutlinedButton.styleFrom(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              minimumSize: const Size(48, 48),
              textStyle: AppTypography.small,
            ),
          ),
        ),
      ],
    );
  }
}

class _ContinueCard extends ConsumerWidget {
  const _ContinueCard({required this.book});

  final LibraryBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progressAsync = ref.watch(readerProgressProvider(book.id));
    final progress = progressAsync.asData?.value;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';
    final locator = progress?.locator;
    final pageLine = locator is PdfLocator && book.pageCount != null
        ? 'Page ${locator.page} of ${book.pageCount}'
        : null;

    return Padding(
      key: const ValueKey('reading-continue-card'),
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final cover = SizedBox(
            width: wide ? 120 : 104,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: BookCover(
                title: book.title,
                author: book.authorLine,
                coverPath: book.coverPath,
              ),
            ),
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                book.title,
                style: AppTypography.bookTitle.copyWith(
                  fontSize: 24,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: AppSpacing.space8),
              Text(
                book.authorLine,
                style: AppTypography.small.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.space24),
              Row(
                children: [
                  Text(
                    'PROGRESS',
                    style: AppTypography.meta.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 2,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    percentLabel,
                    key: const ValueKey('reading-progress-percent'),
                    style: AppTypography.small.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space8),
              LinearProgressIndicator(
                key: const ValueKey('reading-progress-bar'),
                value: percent,
                minHeight: 4,
                backgroundColor: theme.colorScheme.outline,
                valueColor: AlwaysStoppedAnimation(theme.colorScheme.onSurface),
              ),
              if (pageLine != null) ...[
                const SizedBox(height: AppSpacing.space8),
                Text(
                  pageLine,
                  style: AppTypography.small.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.space24),
              FilledButton.icon(
                key: const ValueKey('continue-reading'),
                onPressed: () =>
                    GoRouter.of(context).push('/reader/${book.id}'),
                icon: const Icon(Icons.chrome_reader_mode_outlined, size: 16),
                label: const Text('Continue reading'),
                style: FilledButton.styleFrom(
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.none),
                    ),
                  ),
                  minimumSize: const Size(48, 48),
                  textStyle: AppTypography.small,
                ),
              ),
            ],
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cover,
                const SizedBox(width: AppSpacing.space24),
                Expanded(child: details),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.centerLeft, child: cover),
              const SizedBox(height: AppSpacing.space24),
              details,
            ],
          );
        },
      ),
    );
  }
}

class _UnsupportedBook extends StatelessWidget {
  const _UnsupportedBook({required this.book});

  final LibraryBook book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('reading-unsupported'),
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 104,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: BookCover(
                    title: book.title,
                    author: book.authorLine,
                    coverPath: book.coverPath,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.space24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      style: AppTypography.bookTitle.copyWith(
                        fontSize: 22,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space8),
                    Text(
                      book.authorLine,
                      style: AppTypography.small.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space24),
          Text(
            'The EPUB reader arrives in stage 400.',
            style: AppTypography.body.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'This build opens PDF books. Choose a PDF in the library to keep reading.',
            style: AppTypography.small.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space24),
          OutlinedButton.icon(
            key: const ValueKey('reading-go-library'),
            onPressed: () => GoRouter.of(context).go('/library'),
            icon: const Icon(Icons.library_books_outlined, size: 16),
            label: const Text('Go to the library'),
            style: OutlinedButton.styleFrom(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              minimumSize: const Size(48, 48),
              textStyle: AppTypography.small,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingMessage extends StatelessWidget {
  const _ReadingMessage({
    required this.title,
    required this.message,
    required this.onLibrary,
  });

  final String title;
  final String message;
  final VoidCallback onLibrary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: AppTypography.h2.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            message,
            style: AppTypography.small.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space24),
          OutlinedButton.icon(
            key: const ValueKey('reading-go-library'),
            onPressed: onLibrary,
            icon: const Icon(Icons.library_books_outlined, size: 16),
            label: const Text('Go to the library'),
          ),
        ],
      ),
    );
  }
}
