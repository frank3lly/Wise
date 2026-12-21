import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../../library/data/library_providers.dart';
import '../../library/presentation/widgets/continue_reading_card.dart';

class ReadingScreen extends ConsumerWidget {
  const ReadingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastOpened = ref.watch(lastOpenedBookProvider);

    return SectionScaffold(
      title: 'Reading',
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
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.space24),
            child: ContinueReadingCard(
              book: book,
              keyPrefix: 'reading',
              cardKey: const ValueKey('reading-continue-card'),
              buttonKey: const ValueKey('continue-reading'),
            ),
          );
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
          message: 'Open a PDF or EPUB from the library.',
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
