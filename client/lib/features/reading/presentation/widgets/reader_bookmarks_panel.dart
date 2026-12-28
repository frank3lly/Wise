import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../data/epub_document_controller.dart';
import '../../data/reader_repository.dart';
import '../../domain/bookmark.dart';
import '../../domain/reader_document_controller.dart';
import '../../domain/reading_locator.dart';
import '../reader_location_label.dart';

class ReaderBookmarksPanel extends ConsumerStatefulWidget {
  const ReaderBookmarksPanel({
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
  ConsumerState<ReaderBookmarksPanel> createState() =>
      _ReaderBookmarksPanelState();
}

class _ReaderBookmarksPanelState extends ConsumerState<ReaderBookmarksPanel> {
  bool _saving = false;
  String? _error;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _listenToController();
  }

  @override
  void didUpdateWidget(covariant ReaderBookmarksPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _removeControllerListener(oldWidget.controller);
      _listenToController();
    }
  }

  void _listenToController() {
    final controller = widget.controller;
    if (controller is Listenable) {
      _listening = true;
      (controller as Listenable).addListener(_handleControllerChanged);
    }
  }

  void _removeControllerListener(ReaderDocumentController controller) {
    if (!_listening) return;
    if (controller is Listenable) {
      (controller as Listenable).removeListener(_handleControllerChanged);
    }
    _listening = false;
  }

  void _handleControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _removeControllerListener(widget.controller);
    super.dispose();
  }

  Future<void> _addBookmark() async {
    if (_saving || !widget.controller.isReady) return;
    final position = widget.controller.position;
    if (position == null) {
      setState(() => _error = 'The reading position is not ready yet.');
      return;
    }
    final controller = widget.controller;
    final chapterLabel = controller is EpubReaderControls
        ? (controller as EpubReaderControls).currentChapterLabel?.trim()
        : null;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(readerRepositoryProvider)
          .addBookmark(
            bookId: widget.bookId,
            locator: position.locator,
            label: chapterLabel == null || chapterLabel.isEmpty
                ? null
                : chapterLabel,
          );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The bookmark could not be saved.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _jump(Bookmark bookmark) async {
    setState(() => _error = null);
    try {
      await widget.controller.restore(bookmark.locator);
      if (widget.compact) {
        widget.onClosePanel?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The bookmark could not be opened.');
      }
    }
  }

  Future<void> _edit(Bookmark bookmark) async {
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) =>
          _BookmarkLabelDialog(initialLabel: bookmark.label ?? ''),
    );
    if (result == null || !mounted) return;
    final trimmed = result.trim();
    try {
      await ref
          .read(readerRepositoryProvider)
          .updateBookmarkLabel(bookmark.id, trimmed.isEmpty ? null : trimmed);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The bookmark label could not be saved.');
      }
    }
  }

  Future<void> _delete(Bookmark bookmark) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          title: const Text('Delete this bookmark?'),
          content: const Text(
            'This bookmark will be removed from this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const ValueKey('bookmark-delete-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(readerRepositoryProvider).deleteBookmark(bookmark.id);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The bookmark could not be deleted.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final bookmarksAsync = ref.watch(readerBookmarksProvider(widget.bookId));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.space12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                key: const ValueKey('bookmark-add'),
                onPressed: widget.controller.isReady && !_saving
                    ? _addBookmark
                    : null,
                icon: const WiseIcon(WiseIcons.bookmarkAdd, size: 18),
                label: Text(_saving ? 'Saving…' : 'Add bookmark'),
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
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.space8),
                Text(
                  _error!,
                  key: const ValueKey('bookmark-error'),
                  style: AppTypography.small.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: AppBorders.width,
          color: theme.colorScheme.outline,
        ),
        Expanded(
          child: bookmarksAsync.when(
            loading: () => const Center(
              key: ValueKey('bookmarks-loading'),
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
                  'The bookmarks could not be loaded.',
                  key: const ValueKey('bookmarks-error'),
                  textAlign: TextAlign.center,
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
            ),
            data: (bookmarks) {
              if (bookmarks.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.space24),
                    child: Text(
                      'No bookmarks yet. Add one at the current position to '
                      'return here later.',
                      key: const ValueKey('bookmarks-empty'),
                      textAlign: TextAlign.center,
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: bookmarks.length,
                itemBuilder: (context, index) {
                  final bookmark = bookmarks[index];
                  return Container(
                    key: ValueKey('bookmark-item-${bookmark.id}'),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: theme.colorScheme.outline,
                          width: AppBorders.width,
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: InkWell(
                            key: ValueKey('bookmark-jump-${bookmark.id}'),
                            onTap: () => unawaited(_jump(bookmark)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.space12,
                                vertical: AppSpacing.space12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    readerAnnotationLabel(
                                      locator: bookmark.locator,
                                      explicitLabel: bookmark.label,
                                    ),
                                    key: ValueKey(
                                      'bookmark-title-${bookmark.id}',
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body.copyWith(
                                      color: theme.colorScheme.onSurface,
                                      fontWeight: bookmark.label != null
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.space4),
                                  Text(
                                    bookmark.locator is EpubLocator
                                        ? _formatDate(bookmark.createdAt)
                                        : '${readerLocationLabel(bookmark.locator)} · '
                                              '${_formatDate(bookmark.createdAt)}',
                                    style: AppTypography.meta.copyWith(
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('bookmark-edit-${bookmark.id}'),
                          tooltip: 'Edit label',
                          onPressed: () => unawaited(_edit(bookmark)),
                          icon: const WiseIcon(WiseIcons.edit, size: 18),
                        ),
                        IconButton(
                          key: ValueKey('bookmark-delete-${bookmark.id}'),
                          tooltip: 'Delete bookmark',
                          onPressed: () => unawaited(_delete(bookmark)),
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

String _formatDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

class _BookmarkLabelDialog extends StatefulWidget {
  const _BookmarkLabelDialog({required this.initialLabel});

  final String initialLabel;

  @override
  State<_BookmarkLabelDialog> createState() => _BookmarkLabelDialogState();
}

class _BookmarkLabelDialogState extends State<_BookmarkLabelDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialLabel);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      title: const Text('Edit bookmark label'),
      content: SizedBox(
        width: 260,
        child: TextField(
          key: const ValueKey('bookmark-label-field'),
          controller: _controller,
          autofocus: true,
          onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
          decoration: InputDecoration(
            labelText: 'Label',
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
            ),
            suffixIcon: IconButton(
              key: const ValueKey('bookmark-label-clear'),
              tooltip: 'Clear label',
              onPressed: () => _controller.clear(),
              icon: const WiseIcon(WiseIcons.close, size: 18),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('bookmark-label-save'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
