import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../reading/data/reader_repository.dart';
import '../../reading/domain/highlight.dart';
import '../../reading/domain/reading_locator.dart';
import '../../reading/domain/reading_progress.dart';
import '../../reading/presentation/highlight_colors.dart';
import '../../reading/presentation/reader_location_label.dart';
import '../data/book_repository.dart';
import '../data/library_management_service.dart';
import '../data/library_providers.dart';
import '../domain/book_details.dart';
import '../domain/book_file_name.dart';
import '../domain/reading_status.dart';
import 'widgets/book_cover.dart';
import 'widgets/reading_status_button.dart';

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
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        AppSpacing.space4,
        AppSpacing.space16,
        AppSpacing.space4,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline,
            width: AppBorders.width,
          ),
        ),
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
            'VOLUME / DETAILS',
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
  bool _renamingFile = false;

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

  Future<void> _renameFile() async {
    if (_renamingFile) return;
    final suggested = suggestedBookFileBaseName(
      widget.book.title,
      widget.book.format,
    );
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) =>
          _RenameFileDialog(book: widget.book, initialName: suggested),
    );
    if (name == null || !mounted) return;

    setState(() => _renamingFile = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final service = await ref.read(libraryManagementServiceProvider.future);
      await service.renameFile(widget.book, name);
      if (!mounted) return;
      ref.invalidate(bookDetailsProvider(widget.book.id));
      messenger.showSnackBar(
        const SnackBar(content: Text('File name changed.')),
      );
    } on BookManagementException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('The file could not be renamed.')),
      );
    } finally {
      if (mounted) setState(() => _renamingFile = false);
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
            'Deletes the local file and cover. This cannot be undone.',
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
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final book = widget.book;
    final progress = ref.watch(readerProgressProvider(book.id)).asData?.value;
    final highlights =
        ref.watch(readerHighlightsProvider(book.id)).asData?.value ??
        const <Highlight>[];
    final chapterLabels =
        ref.watch(bookChapterLabelsProvider(book.id)).asData?.value ??
        const <int, String>{};

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.medium;
        final cover = SizedBox(
          width: wide ? 280 : 200,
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

        final metadata = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${book.format.label} / '
              '${book.pageCount != null ? '${book.pageCount} PP / ' : ''}'
              '${book.status.label.toUpperCase()}',
              key: const ValueKey('details-kicker'),
              style: AppTypography.meta.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 1.8,
              ),
            ),
            const SizedBox(height: AppSpacing.space8),
            _TitleBlock(book: book),
            const SizedBox(height: AppSpacing.space16),
            _TagPills(book: book, progress: progress),
            const SizedBox(height: AppSpacing.space16),
            _ProgressStrip(book: book, progress: progress),
            const SizedBox(height: AppSpacing.space12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('read-book'),
                onPressed: () =>
                    GoRouter.of(context).push('/reader/${book.id}'),
                icon: const Icon(Icons.chrome_reader_mode_outlined, size: 16),
                label: Text(progress == null ? 'Read' : 'Continue reading'),
                style: FilledButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  backgroundColor: AppColors.paper,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.none),
                    ),
                  ),
                  minimumSize: const Size(48, 48),
                  textStyle: AppTypography.small,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.space24),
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
            _HighlightsPreview(
              highlights: highlights,
              chapterLabels: chapterLabels,
            ),
            if (book.description != null &&
                book.description!.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.space24),
              Text(
                'ABOUT',
                style: AppTypography.meta.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: AppSpacing.space8),
              Text(
                book.description!.trim(),
                style: AppTypography.body.copyWith(color: foreground),
              ),
            ],
            const SizedBox(height: AppSpacing.space24),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: OutlinedButton.icon(
                    key: const ValueKey('change-file-name'),
                    onPressed: _renamingFile ? null : _renameFile,
                    icon: const Icon(Icons.drive_file_rename_outline, size: 16),
                    label: Text(
                      _renamingFile ? 'Renaming…' : 'Change file name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: foreground,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space4,
                      ),
                      textStyle: AppTypography.small,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.space8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    key: const ValueKey('remove-book'),
                    onPressed: _removing ? null : _remove,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: Text(
                      _removing ? 'Removing…' : 'Remove book',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: foreground,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space4,
                      ),
                      textStyle: AppTypography.small,
                    ),
                  ),
                ),
              ],
            ),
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
                      children: [cover],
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
            fontSize: 32,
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
          style: AppTypography.meta.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

class _TagPills extends StatelessWidget {
  const _TagPills({required this.book, required this.progress});

  final BookDetails book;
  final ReadingProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final percent = ((progress?.percent ?? 0).clamp(0.0, 1.0) * 100).round();
    final tags = <String>[
      book.format.label.toUpperCase(),
      formatFileSize(book.fileSize).toUpperCase(),
      if (book.pageCount != null) '${book.pageCount} PP',
    ];

    Widget pill(String label, {bool solid = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space8,
          vertical: AppSpacing.space4,
        ),
        decoration: BoxDecoration(
          color: solid ? foreground : Colors.transparent,
          border: Border.all(
            color: solid ? foreground : outline,
            width: AppBorders.width,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.meta.copyWith(
            color: solid ? theme.scaffoldBackgroundColor : foreground,
            fontWeight: solid ? FontWeight.w600 : FontWeight.w400,
            letterSpacing: 0.8,
          ),
        ),
      );
    }

    return Wrap(
      spacing: AppSpacing.space8,
      runSpacing: AppSpacing.space8,
      children: [
        for (final tag in tags) pill(tag),
        if (progress != null) pill('$percent%', solid: true),
      ],
    );
  }
}

class _ProgressStrip extends StatelessWidget {
  const _ProgressStrip({required this.book, required this.progress});

  final BookDetails book;
  final ReadingProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final percent = (progress?.percent ?? 0).clamp(0.0, 1.0);
    final percentLabel = '${(percent * 100).round()}%';
    final locator = progress?.locator;
    final String locationLabel;
    if (locator is PdfLocator && book.pageCount != null) {
      locationLabel = 'Page ${locator.page} of ${book.pageCount}';
    } else if (book.format.label == 'EPUB') {
      locationLabel = '$percentLabel read';
    } else {
      locationLabel = progress == null ? 'Not started' : '$percentLabel read';
    }

    return Column(
      key: const ValueKey('details-progress-strip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                locationLabel,
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ),
            Text(
              percentLabel,
              style: AppTypography.meta.copyWith(color: foreground),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        LinearProgressIndicator(
          key: const ValueKey('details-progress-bar'),
          value: percent,
          minHeight: 2,
          backgroundColor: outline,
          valueColor: AlwaysStoppedAnimation(foreground),
        ),
      ],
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
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'READING STATUS',
          style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
        ),
        const SizedBox(height: AppSpacing.space8),
        Row(
          key: const ValueKey('status-control-row'),
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final value in ReadingStatus.values)
              ReadingStatusCircleButton(
                buttonKey: ValueKey('status-${value.wireValue}'),
                icon: readingStatusIcon(value),
                label: value.label,
                selected: value == status,
                enabled: enabled,
                onTap: () => onChanged(value),
                size: 38,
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

class _HighlightsPreview extends StatelessWidget {
  const _HighlightsPreview({
    required this.highlights,
    required this.chapterLabels,
  });

  final List<Highlight> highlights;
  final Map<int, String> chapterLabels;

  String _locationLabel(Highlight highlight) {
    final locator = highlight.locator;
    if (locator is EpubLocator) {
      final label = chapterLabels[locator.chapterIndex]?.trim();
      if (label != null && label.isNotEmpty) return label;
    }
    return readerLocationLabel(locator);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;

    return Column(
      key: const ValueKey('details-highlights-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'NOTES & HIGHLIGHTS',
                style: AppTypography.meta.copyWith(
                  color: muted,
                  letterSpacing: 2,
                ),
              ),
            ),
            Text(
              highlights.length.toString().padLeft(2, '0'),
              style: AppTypography.meta.copyWith(color: muted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        if (highlights.isEmpty)
          Text(
            'No highlights yet.',
            key: const ValueKey('details-highlights-empty'),
            style: AppTypography.small.copyWith(color: muted),
          )
        else
          for (var index = 0; index < highlights.length && index < 4; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.space12),
              child: Container(
                key: ValueKey('details-highlight-${highlights[index].id}'),
                padding: const EdgeInsets.only(left: AppSpacing.space12),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: highlightColorFor(highlights[index].color),
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      highlights[index].text ?? 'Selected text',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bookTitle.copyWith(
                        fontSize: 14,
                        color: foreground,
                      ),
                    ),
                    if (highlights[index].note != null &&
                        highlights[index].note!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.space4),
                      Text(
                        highlights[index].note!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.small.copyWith(color: muted),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.space4),
                    Text(
                      _locationLabel(highlights[index]),
                      style: AppTypography.meta.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _RenameFileDialog extends StatefulWidget {
  const _RenameFileDialog({required this.book, required this.initialName});

  final BookDetails book;
  final String initialName;

  @override
  State<_RenameFileDialog> createState() => _RenameFileDialogState();
}

class _RenameFileDialogState extends State<_RenameFileDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final error = validateBookFileBaseName(
      _controller.text,
      widget.book.format,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context)
        .pop(normalizeBookFileBaseName(_controller.text, widget.book.format));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('rename-file-dialog'),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      title: const Text('Change file name'),
      content: SizedBox(
        width: 320,
        child: TextField(
          key: const ValueKey('rename-file-field'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          decoration: InputDecoration(
            labelText: 'File name',
            suffixText: '.${widget.book.format.extension}',
            errorText: _error,
            errorMaxLines: 2,
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('rename-file-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('rename-file-confirm'),
          onPressed: _submit,
          child: const Text('Rename'),
        ),
      ],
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
