import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/highlight.dart';
import '../highlight_colors.dart';

/// Shows the highlight creation or editing sheet.
///
/// Returns true when the highlight was saved or deleted.
Future<bool> showHighlightSheet(
  BuildContext context, {
  required String previewText,
  required HighlightColor initialColor,
  String? initialNote,
  bool allowDelete = false,
  required Future<void> Function(HighlightColor color, String? note) onSave,
  Future<void> Function()? onDelete,
}) async {
  final theme = Theme.of(context);
  final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.medium;
  Widget buildSheet({required bool showHandle, required bool inDialog}) {
    return HighlightSheet(
      previewText: previewText,
      initialColor: initialColor,
      initialNote: initialNote,
      allowDelete: allowDelete,
      showHandle: showHandle,
      inDialog: inDialog,
      onSave: onSave,
      onDelete: onDelete,
    );
  }

  if (wide) {
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: theme.scaffoldBackgroundColor,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: buildSheet(showHandle: false, inDialog: true),
            ),
          ),
        );
      },
    );
    return saved == true;
  }

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: theme.scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
    ),
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: buildSheet(showHandle: true, inDialog: false),
          ),
        ),
      );
    },
  );
  return saved == true;
}

class HighlightSheet extends StatefulWidget {
  const HighlightSheet({
    super.key,
    required this.previewText,
    required this.initialColor,
    required this.onSave,
    this.initialNote,
    this.allowDelete = false,
    this.onDelete,
    this.showHandle = false,
    this.inDialog = false,
  });

  final String previewText;
  final HighlightColor initialColor;
  final String? initialNote;
  final bool allowDelete;
  final bool showHandle;
  final bool inDialog;
  final Future<void> Function(HighlightColor color, String? note) onSave;
  final Future<void> Function()? onDelete;

  @override
  State<HighlightSheet> createState() => _HighlightSheetState();
}

class _HighlightSheetState extends State<HighlightSheet> {
  late HighlightColor _color;
  late final TextEditingController _noteController;
  bool _saving = false;
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _noteController = TextEditingController(text: widget.initialNote ?? '');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _deleting) return;
    final note = _noteController.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_color, note.isEmpty ? null : note);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'The highlight could not be saved.';
        });
      }
    }
  }

  Future<void> _delete() async {
    if (_deleting || _saving || widget.onDelete == null) return;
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
              key: const ValueKey('highlight-sheet-delete-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.onDelete!();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = 'The highlight could not be deleted.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final busy = _saving || _deleting;

    return Padding(
      key: const ValueKey('highlight-sheet'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHandle)
            Center(
              child: Container(
                key: const ValueKey('highlight-sheet-handle'),
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.space12),
                color: outline,
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.allowDelete ? 'Edit highlight' : 'New highlight',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              if (widget.allowDelete)
                TextButton.icon(
                  key: const ValueKey('highlight-sheet-delete'),
                  onPressed: busy ? null : _delete,
                  icon: const WiseIcon(WiseIcons.trash, size: 16),
                  label: const Text('Delete'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.space12),
            decoration: BoxDecoration(
              border: Border.all(color: outline, width: AppBorders.width),
            ),
            child: Text(
              _truncatePreview(widget.previewText),
              key: const ValueKey('highlight-preview'),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bookTitle.copyWith(
                fontSize: 14,
                height: 1.5,
                color: foreground,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space16),
          Text(
            'COLOR',
            style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
          ),
          const SizedBox(height: AppSpacing.space8),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space8,
            children: [
              for (final color in HighlightColor.values)
                ChoiceChip(
                  key: ValueKey('highlight-color-${color.wireValue}'),
                  selected: _color == color,
                  showCheckmark: true,
                  backgroundColor: Colors.transparent,
                  selectedColor: foreground.withValues(alpha: 0.14),
                  side: BorderSide(
                    color: _color == color ? foreground : outline,
                    width: AppBorders.width,
                  ),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.none),
                    ),
                  ),
                  avatar: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: highlightColorFor(color),
                      border: Border.all(
                        color: outline,
                        width: AppBorders.width,
                      ),
                    ),
                  ),
                  label: Text(color.label),
                  labelStyle: AppTypography.small.copyWith(color: foreground),
                  onSelected: busy
                      ? null
                      : (_) => setState(() => _color = color),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space16),
          TextField(
            key: const ValueKey('highlight-note-field'),
            controller: _noteController,
            enabled: !busy,
            minLines: 2,
            maxLines: 4,
            style: AppTypography.body.copyWith(color: foreground),
            decoration: InputDecoration(
              labelText: 'Note (optional)',
              labelStyle: AppTypography.small.copyWith(color: muted),
              alignLabelWithHint: true,
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.space12),
            Text(
              _error!,
              key: const ValueKey('highlight-sheet-error'),
              style: AppTypography.small.copyWith(color: foreground),
            ),
          ],
          const SizedBox(height: AppSpacing.space16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const ValueKey('highlight-sheet-cancel'),
                onPressed: busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: AppSpacing.space8),
              FilledButton(
                key: const ValueKey('highlight-sheet-save'),
                onPressed: busy ? null : _save,
                style: FilledButton.styleFrom(
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.none),
                    ),
                  ),
                  minimumSize: const Size(48, 48),
                  textStyle: AppTypography.small,
                ),
                child: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _truncatePreview(String text) {
  final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) return 'No text snapshot';
  if (normalized.length <= 240) return normalized;
  return '${normalized.substring(0, 237)}…';
}
