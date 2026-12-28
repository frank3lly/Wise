import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/reader_document_controller.dart';
import '../../domain/reader_outline_entry.dart';

class ReaderContentsPanel extends StatefulWidget {
  const ReaderContentsPanel({super.key, required this.controller});

  final ReaderDocumentController controller;

  @override
  State<ReaderContentsPanel> createState() => _ReaderContentsPanelState();
}

class _ReaderContentsPanelState extends State<ReaderContentsPanel> {
  Future<List<ReaderOutlineEntry>>? _outlineFuture;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _startLoad();
  }

  @override
  void didUpdateWidget(covariant ReaderContentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _removeListener();
      _outlineFuture = null;
      _startLoad();
    }
  }

  void _startLoad() {
    if (_outlineFuture != null) return;
    if (!widget.controller.isReady) {
      final controller = widget.controller;
      if (controller is Listenable) {
        _listening = true;
        (controller as Listenable).addListener(_handleControllerChanged);
      }
      return;
    }
    _outlineFuture = widget.controller.loadOutline();
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    if (_outlineFuture == null && widget.controller.isReady) {
      _removeListener();
      setState(() {
        _outlineFuture = widget.controller.loadOutline();
      });
    }
  }

  void _removeListener() {
    if (!_listening) return;
    final controller = widget.controller;
    if (controller is Listenable) {
      (controller as Listenable).removeListener(_handleControllerChanged);
    }
    _listening = false;
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final future = _outlineFuture;
    if (future == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.space24),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }

    return FutureBuilder<List<ReaderOutlineEntry>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.space24),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return const _PanelMessage(
            key: ValueKey('outline-error'),
            message: 'The table of contents could not be loaded.',
          );
        }
        final entries = snapshot.data ?? const <ReaderOutlineEntry>[];
        if (entries.isEmpty) {
          return const _PanelMessage(
            key: ValueKey('outline-empty'),
            message: 'This book has no table of contents.',
          );
        }
        return _OutlineTree(entries: entries, onJump: _jump);
      },
    );
  }

  void _jump(ReaderOutlineEntry entry) {
    unawaited(widget.controller.goToOutline(entry));
  }
}

class _PanelMessage extends StatelessWidget {
  const _PanelMessage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: AppTypography.small.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _OutlineTree extends StatefulWidget {
  const _OutlineTree({required this.entries, required this.onJump});

  final List<ReaderOutlineEntry> entries;
  final ValueChanged<ReaderOutlineEntry> onJump;

  @override
  State<_OutlineTree> createState() => _OutlineTreeState();
}

class _OutlineTreeState extends State<_OutlineTree> {
  final Set<String> _collapsed = <String>{};

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.space8),
      children: [
        for (var i = 0; i < widget.entries.length; i++)
          ..._buildNode(widget.entries[i], '$i', 0),
      ],
    );
  }

  List<Widget> _buildNode(ReaderOutlineEntry entry, String path, int depth) {
    final theme = Theme.of(context);
    final hasChildren = entry.children.isNotEmpty;
    final collapsed = hasChildren && _collapsed.contains(path);
    final row = Padding(
      padding: EdgeInsets.only(left: depth * 14.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasChildren)
            IconButton(
              key: ValueKey('outline-toggle-$path'),
              tooltip: collapsed ? 'Expand' : 'Collapse',
              onPressed: () {
                setState(() {
                  if (collapsed) {
                    _collapsed.remove(path);
                  } else {
                    _collapsed.add(path);
                  }
                });
              },
              icon: WiseIcon(
                collapsed ? WiseIcons.chevronRight : WiseIcons.chevronDown,
                size: 20,
              ),
              color: theme.colorScheme.onSurface,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            )
          else
            const SizedBox(width: 40, height: 40),
          Expanded(
            child: TextButton(
              key: ValueKey('outline-entry-$path'),
              onPressed: entry.canJump ? () => widget.onJump(entry) : null,
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.space4,
                  vertical: AppSpacing.space4,
                ),
                foregroundColor: theme.colorScheme.onSurface,
                disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
                textStyle: AppTypography.small,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
              ),
              child: Text(
                entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );

    return [
      row,
      if (hasChildren && !collapsed)
        for (var i = 0; i < entry.children.length; i++)
          ..._buildNode(entry.children[i], '$path.$i', depth + 1),
    ];
  }
}
