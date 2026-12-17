import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../data/reader_repository.dart';
import '../../domain/highlight.dart';
import '../../domain/reader_document_controller.dart';
import '../reader_location_label.dart';
import 'highlight_sheet.dart';
import 'pdf_highlight_painter.dart';

class ReaderHighlightsPanel extends ConsumerStatefulWidget {
  const ReaderHighlightsPanel({
    super.key,
    required this.bookId,
    required this.controller,
  });

  final String bookId;
  final ReaderDocumentController controller;

  @override
  ConsumerState<ReaderHighlightsPanel> createState() =>
      _ReaderHighlightsPanelState();
}

class _ReaderHighlightsPanelState extends ConsumerState<ReaderHighlightsPanel> {
  String? _error;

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
              if (highlights.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.space24),
                    child: Text(
                      'No highlights yet. Select text in the book and choose '
                      'Highlight to save one.',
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
                                    width: 12,
                                    height: 12,
                                    margin: const EdgeInsets.only(
                                      top: AppSpacing.space4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PdfHighlightPainter.colorFor(
                                        highlight.color,
                                      ),
                                      border: Border.all(
                                        color: muted,
                                        width: AppBorders.width,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.space12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          readerLocationLabel(
                                            highlight.locator,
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
                          key: ValueKey('highlight-delete-${highlight.id}'),
                          tooltip: 'Delete highlight',
                          onPressed: () => unawaited(_delete(highlight)),
                          icon: const Icon(Icons.delete_outline, size: 18),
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
