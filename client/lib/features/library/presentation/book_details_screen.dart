import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../design/tokens.dart';
import '../../reading/data/reader_repository.dart';
import '../../reading/spike/epub_spike_config.dart';
import '../data/book_repository.dart';
import '../data/library_providers.dart';
import '../domain/book_details.dart';
import '../domain/book_format.dart';
import '../domain/reading_status.dart';
import 'widgets/book_cover.dart';

class BookDetailsScreen extends ConsumerWidget {
  const BookDetailsScreen({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final details = ref.watch(bookDetailsProvider(bookId));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _DetailsHeader(onBack: () => _goBack(context)),
            Expanded(
              child: details.when(
                skipLoadingOnReload: true,
                data: (book) {
                  if (book == null) {
                    return _NotFound(onBack: () => _goBack(context));
                  }
                  return _DetailsBody(book: book);
                },
                loading: () => const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                ),
                error: (error, stackTrace) => _DetailsError(
                  onRetry: () => ref.invalidate(bookDetailsProvider(bookId)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }
}

class _DetailsHeader extends StatelessWidget {
  const _DetailsHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        AppSpacing.space4,
        AppSpacing.space16,
        AppSpacing.space4,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 20),
          ),
          const SizedBox(width: AppSpacing.space4),
          Text(
            'BOOK / DETAILS',
            style: AppTypography.meta.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsBody extends ConsumerStatefulWidget {
  const _DetailsBody({required this.book});

  final BookDetails book;

  @override
  ConsumerState<_DetailsBody> createState() => _DetailsBodyState();
}

class _DetailsBodyState extends ConsumerState<_DetailsBody> {
  bool _savingStatus = false;
  bool _savingRating = false;
  bool _removing = false;

  Future<void> _changeStatus(ReadingStatus status) async {
    if (_savingStatus || status == widget.book.status) return;
    setState(() => _savingStatus = true);
    try {
      await ref
          .read(bookRepositoryProvider)
          .updateStatus(widget.book.id, status);
      ref.invalidate(bookDetailsProvider(widget.book.id));
    } catch (_) {
      if (mounted) {
        _message('The reading status could not be changed.');
      }
    } finally {
      if (mounted) setState(() => _savingStatus = false);
    }
  }

  Future<void> _changeRating(int value) async {
    if (_savingRating) return;
    final next = widget.book.rating == value ? null : value;
    setState(() => _savingRating = true);
    try {
      await ref.read(bookRepositoryProvider).updateRating(widget.book.id, next);
      ref.invalidate(bookDetailsProvider(widget.book.id));
    } catch (_) {
      if (mounted) {
        _message('The rating could not be changed.');
      }
    } finally {
      if (mounted) setState(() => _savingRating = false);
    }
  }

  Future<void> _remove() async {
    if (_removing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          title: const Text('Remove this book?'),
          content: const Text(
            'The local book file and cover will be deleted from this device. '
            'The book leaves the library and this cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removing = true);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final service = await ref.read(libraryManagementServiceProvider.future);
      final result = await service.remove(widget.book);
      if (!mounted) return;
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/library');
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.hasFailures
                ? 'Book removed, but its local file could not be deleted.'
                : 'Book removed.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _removing = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('The book could not be removed.')),
      );
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;

    return LayoutBuilder(
      builder: (context, constraints) {
        final theme = Theme.of(context);
        final wide = constraints.maxWidth >= AppBreakpoints.medium;
        final progress = book.format == BookFormat.pdf
            ? ref.watch(readerProgressProvider(book.id)).asData?.value
            : null;

        final cover = SizedBox(
          width: wide ? 280 : 200,
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: BookCover(
              title: book.title,
              author: book.authorLine,
              coverPath: book.coverPath,
            ),
          ),
        );

        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (book.format == BookFormat.pdf) ...[
              FilledButton.icon(
                key: const ValueKey('read-book'),
                onPressed: () =>
                    GoRouter.of(context).push('/reader/${book.id}'),
                icon: const Icon(Icons.chrome_reader_mode_outlined, size: 16),
                label: Text(progress == null ? 'Read' : 'Continue reading'),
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
              const SizedBox(height: AppSpacing.space24),
            ] else ...[
              Text(
                'The EPUB reader arrives in the next stage.',
                key: const ValueKey('epub-reader-note'),
                style: AppTypography.small.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (kEpubSpikeEnabled) ...[
                const SizedBox(height: AppSpacing.space12),
                OutlinedButton.icon(
                  key: const ValueKey('epub-spike-open'),
                  onPressed: () =>
                      GoRouter.of(context).push('/debug/epub-spike/${book.id}'),
                  icon: const Icon(Icons.science_outlined, size: 16),
                  label: const Text('Open EPUB engine spike'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    side: BorderSide(
                      color: theme.colorScheme.outline,
                      width: AppBorders.width,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppRadii.none),
                      ),
                    ),
                    minimumSize: const Size(48, 44),
                    textStyle: AppTypography.small,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.space24),
            ],
            _StatusControl(
              status: book.status,
              enabled: !_savingStatus,
              onChanged: _changeStatus,
            ),
            const SizedBox(height: AppSpacing.space24),
            _RatingControl(
              rating: book.rating,
              enabled: !_savingRating,
              onChanged: _changeRating,
            ),
            const SizedBox(height: AppSpacing.space24),
            OutlinedButton.icon(
              key: const ValueKey('remove-book'),
              onPressed: _removing ? null : _remove,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(_removing ? 'Removing…' : 'Remove book'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outline,
                  width: AppBorders.width,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
                minimumSize: const Size(48, 44),
                textStyle: AppTypography.small,
              ),
            ),
            const SizedBox(height: AppSpacing.space24),
            const _DeviceNote(),
          ],
        );

        final metadata = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TitleBlock(book: book),
            const SizedBox(height: AppSpacing.space24),
            _MetadataBlock(book: book),
            if (book.description != null &&
                book.description!.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.space24),
              Text(
                'ABOUT',
                style: AppTypography.meta.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: AppSpacing.space8),
              Text(
                book.description!.trim(),
                style: AppTypography.body.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ],
        );

        final content = wide
            ? Row(
                key: const ValueKey('details-wide'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 280,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cover,
                        const SizedBox(height: AppSpacing.space32),
                        controls,
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space32),
                  Expanded(child: metadata),
                ],
              )
            : Column(
                key: const ValueKey('details-compact'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: cover),
                  const SizedBox(height: AppSpacing.space24),
                  metadata,
                  const SizedBox(height: AppSpacing.space24),
                  controls,
                ],
              );

        return SingleChildScrollView(
          padding: EdgeInsets.all(
            wide ? AppSpacing.space32 : AppSpacing.space16,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: content,
            ),
          ),
        );
      },
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.book});

  final BookDetails book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          book.title,
          style: AppTypography.bookTitle.copyWith(
            fontSize: 30,
            color: theme.colorScheme.onSurface,
            height: 1.15,
          ),
        ),
        if (book.subtitle != null && book.subtitle!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space8),
          Text(
            book.subtitle!,
            style: AppTypography.body.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.space8),
        Text(
          book.authorLine,
          style: AppTypography.small.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _MetadataBlock extends StatelessWidget {
  const _MetadataBlock({required this.book});

  final BookDetails book;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MetaRow(label: 'FORMAT', value: book.format.label, muted: muted),
        _MetaRow(
          label: 'FILE SIZE',
          value: formatFileSize(book.fileSize),
          muted: muted,
        ),
        if (book.pageCount != null)
          _MetaRow(label: 'PAGES', value: '${book.pageCount}', muted: muted),
        _MetaRow(label: 'STATUS', value: book.status.label, muted: muted),
        _MetaRow(
          label: 'RATING',
          value: book.rating == null ? 'Unrated' : '${book.rating} / 5',
          muted: muted,
        ),
        _MetaRow(
          label: 'IMPORTED',
          value: formatDate(book.importedAt),
          muted: muted,
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    required this.muted,
  });

  final String label;
  final String value;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: AppTypography.meta.copyWith(color: muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.body.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusControl extends StatelessWidget {
  const _StatusControl({
    required this.status,
    required this.enabled,
    required this.onChanged,
  });

  final ReadingStatus status;
  final bool enabled;
  final ValueChanged<ReadingStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'READING STATUS',
          style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
        ),
        const SizedBox(height: AppSpacing.space8),
        Wrap(
          spacing: AppSpacing.space8,
          runSpacing: AppSpacing.space8,
          children: [
            for (final value in ReadingStatus.values)
              ChoiceChip(
                key: ValueKey('status-${value.wireValue}'),
                selected: value == status,
                showCheckmark: true,
                checkmarkColor: foreground,
                backgroundColor: Colors.transparent,
                selectedColor: foreground.withValues(alpha: 0.14),
                side: BorderSide(
                  color: value == status
                      ? foreground
                      : theme.colorScheme.outline,
                  width: AppBorders.width,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
                label: Text(value.label),
                labelStyle: AppTypography.small.copyWith(
                  color: foreground,
                  fontWeight: value == status
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
                onSelected: enabled ? (_) => onChanged(value) : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _RatingControl extends StatelessWidget {
  const _RatingControl({
    required this.rating,
    required this.enabled,
    required this.onChanged,
  });

  final int? rating;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RATING',
          style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
        ),
        const SizedBox(height: AppSpacing.space4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: AppSpacing.space4,
          children: [
            for (var value = 1; value <= 5; value++)
              IconButton(
                key: ValueKey('rating-$value'),
                tooltip: rating == value ? 'Clear rating' : 'Rate $value',
                onPressed: enabled ? () => onChanged(value) : null,
                icon: Icon(
                  value <= (rating ?? 0) ? Icons.star : Icons.star_border,
                  size: 24,
                ),
                color: foreground,
                visualDensity: VisualDensity.compact,
              ),
            const SizedBox(width: AppSpacing.space8),
            Text(
              rating == null ? 'Unrated' : '$rating / 5',
              style: AppTypography.small.copyWith(color: muted),
            ),
          ],
        ),
      ],
    );
  }
}

class _DeviceNote extends StatelessWidget {
  const _DeviceNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space12),
      child: Text(
        'The book file and cover stay on this device. Removing the book '
        'deletes them from this device only.',
        style: AppTypography.small.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const ValueKey('details-not-found'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'BOOK / NOT FOUND',
              style: AppTypography.meta.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: AppSpacing.space16),
            Text(
              'This book is not in the library.',
              style: AppTypography.h2.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space8),
            Text(
              'It may have been removed from this device.',
              style: AppTypography.small.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space24),
            OutlinedButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to the library'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailsError extends StatelessWidget {
  const _DetailsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'The book could not be read.',
              style: AppTypography.h2.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space16),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kilobytes = bytes / 1024;
  if (kilobytes < 1024) {
    return '${kilobytes.toStringAsFixed(kilobytes >= 100 ? 0 : 1)} KB';
  }
  final megabytes = kilobytes / 1024;
  return '${megabytes.toStringAsFixed(megabytes >= 10 ? 1 : 2)} MB';
}

String formatDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
