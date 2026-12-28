import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../data/epub_document_controller.dart';
import '../../data/reader_repository.dart';
import '../../domain/highlight.dart';
import '../../domain/reader_document_controller.dart';
import '../../domain/reading_locator.dart';
import '../highlight_colors.dart';
import '../reader_location_label.dart';
import 'highlight_sheet.dart';

class ReaderHighlightsPanel extends ConsumerStatefulWidget {
  const ReaderHighlightsPanel({
    super.key,
    required this.bookId,
    required this.controller,
    this.compact = false,
    this.onClosePanel,
  });

  final String bookId;
  final ReaderDocumentController controller;
  final bool compact;
  final VoidCallback? onClosePanel;

  @override
  ConsumerState<ReaderHighlightsPanel> createState() =>
      _ReaderHighlightsPanelState();
}

class _ReaderHighlightsPanelState extends ConsumerState<ReaderHighlightsPanel> {
  String? _error;
  final Map<String, String> _chapterLabels = {};
  final Set<String> _requestedChapterCfis = {};

  @override
  void didUpdateWidget(covariant ReaderHighlightsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        oldWidget.bookId != widget.bookId) {
      _chapterLabels.clear();
      _requestedChapterCfis.clear();
    }
  }

  void _ensureChapterLabels(List<Highlight> highlights) {
    final controller = widget.controller;
    if (controller is! EpubReaderControls || !controller.isReady) return;
    final epubControls = controller as EpubReaderControls;
    final pending = <String>[];
    for (final highlight in highlights) {
      final locator = highlight.locator;
      if (locator is! EpubLocator) continue;
      final cfi = locator.cfi;
      if (cfi.isEmpty ||
          _chapterLabels.containsKey(cfi) ||
          _requestedChapterCfis.contains(cfi)) {
        continue;
      }
      _requestedChapterCfis.add(cfi);
      pending.add(cfi);
    }
    if (pending.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_resolveChapterLabels(epubControls, pending));
    });
  }

  Future<void> _resolveChapterLabels(
    EpubReaderControls controller,
    List<String> cfis,
  ) async {
    try {
      final labels = await controller.resolveChapterLabels(cfis);
      if (!mounted) return;
      final resolved = <String, String>{
        for (final entry in labels.entries)
          if (entry.value != null && entry.value!.trim().isNotEmpty)
            entry.key: entry.value!.trim(),
      };
      if (resolved.isEmpty) return;
      setState(() => _chapterLabels.addAll(resolved));
    } catch (_) {
      // Fall back to the local chapter index when labels cannot be resolved.
    }
  }

  String _locationLabel(Highlight highlight) {
    final locator = highlight.locator;
    if (locator is EpubLocator) {
      final label = _chapterLabels[locator.cfi];
      if (label != null && label.isNotEmpty) return label;
    }
    return readerLocationLabel(locator);
  }

  Future<void> _jump(Highlight highlight) async {
    setState(() => _error = null);
    try {
      await widget.controller.restore(highlight.locator);
      if (widget.compact) {
        widget.onClosePanel?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The highlight could not be opened.');
      }
    }
  }

  Future<void> _edit(Highlight highlight) async {
    final repository = ref.read(readerRepositoryProvider);
    await showHighlightSheet(
      context,
      previewText: highlight.text ?? readerLocationLabel(highlight.locator),
      initialColor: highlight.color,
      initialNote: highlight.note,
      allowDelete: true,
      onSave: (color, note) => repository.updateHighlight(
        id: highlight.id,
        color: color,
        note: note,
      ),
      onDelete: () => repository.deleteHighlight(highlight.id),
    );
  }

  Future<void> _delete(Highlight highlight) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          title: const Text('Delete this highlight?'),
          content: const Text(
            'This highlight and its note will be removed from this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const ValueKey('highlight-delete-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(readerRepositoryProvider).deleteHighlight(highlight.id);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The highlight could not be deleted.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final highlightsAsync = ref.watch(readerHighlightsProvider(widget.bookId));

    return Column(
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.space12),
            child: Text(
              _error!,
              key: const ValueKey('highlight-error'),
              style: AppTypography.small.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        Expanded(
          child: highlightsAsync.when(
            loading: () => const Center(
              key: ValueKey('highlights-loading'),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
            error: (error, stackTrace) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.space24),
                child: Text(
                  'The highlights could not be loaded.',
                  key: const ValueKey('highlights-error'),
                  textAlign: TextAlign.center,
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
            ),
            data: (highlights) {
              _ensureChapterLabels(highlights);
              if (highlights.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.space24),
                    child: Text(
                      'No highlights yet. Select text in the book and choose '
                      'a color to save one.',
                      key: const ValueKey('highlights-empty'),
                      textAlign: TextAlign.center,
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: highlights.length,
                itemBuilder: (context, index) {
                  final highlight = highlights[index];
                  return Container(
                    key: ValueKey('highlight-item-${highlight.id}'),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: theme.colorScheme.outline,
                          width: AppBorders.width,
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: InkWell(
                            key: ValueKey('highlight-edit-${highlight.id}'),
                            onTap: () => unawaited(_edit(highlight)),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.space12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    key: ValueKey(
                                      'highlight-color-mark-${highlight.id}',
                                    ),
                                    width: 3,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: highlightColorFor(highlight.color),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.space12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _locationLabel(highlight),
                                          key: ValueKey(
                                            'highlight-location-${highlight.id}',
                                          ),
                                          style: AppTypography.meta.copyWith(
                                            color: muted,
                                            letterSpacing: 1.2,
                                          ),
                                        ),
                                        const SizedBox(
                                          height: AppSpacing.space4,
                                        ),
                                        Text(
                                          highlight.text ?? 'Selected text',
                                          key: ValueKey(
                                            'highlight-excerpt-${highlight.id}',
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bookTitle
                                              .copyWith(
                                                fontSize: 13,
                                                height: 1.4,
                                                color:
                                                    theme.colorScheme.onSurface,
                                              ),
                                        ),
                                        if (highlight.note != null &&
                                            highlight.note!.isNotEmpty) ...[
                                          const SizedBox(
                                            height: AppSpacing.space4,
                                          ),
                                          Text(
                                            highlight.note!,
                                            key: ValueKey(
                                              'highlight-note-${highlight.id}',
                                            ),
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.small.copyWith(
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('highlight-jump-${highlight.id}'),
                          tooltip: 'Go to highlight',
                          onPressed: () => unawaited(_jump(highlight)),
                          icon: const WiseIcon(WiseIcons.locate, size: 18),
                        ),
                        IconButton(
                          key: ValueKey('highlight-delete-${highlight.id}'),
                          tooltip: 'Delete highlight',
                          onPressed: () => unawaited(_delete(highlight)),
                          icon: const WiseIcon(WiseIcons.trash, size: 18),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
