import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';

class ReaderPanelTabInfo {
  const ReaderPanelTabInfo({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final WiseIcons icon;
}

/// The shared tabbed panel used for contents, search and annotations.
class ReaderPanel extends StatefulWidget {
  const ReaderPanel({
    super.key,
    required this.tabs,
    required this.initialTabId,
    required this.builder,
    required this.onClose,
    this.onTabChanged,
    this.showHandle = false,
  });

  final List<ReaderPanelTabInfo> tabs;
  final String initialTabId;
  final Widget Function(BuildContext context, String tabId) builder;
  final VoidCallback onClose;
  final ValueChanged<String>? onTabChanged;
  final bool showHandle;

  @override
  State<ReaderPanel> createState() => _ReaderPanelState();
}

class _ReaderPanelState extends State<ReaderPanel> {
  late String _selectedTabId;

  @override
  void initState() {
    super.initState();
    _selectedTabId = _validTabId(widget.initialTabId);
  }

  @override
  void didUpdateWidget(covariant ReaderPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTabId != oldWidget.initialTabId &&
        widget.tabs.any((tab) => tab.id == widget.initialTabId) &&
        widget.initialTabId != _selectedTabId) {
      _selectedTabId = widget.initialTabId;
    }
  }

  String _validTabId(String id) {
    if (widget.tabs.any((tab) => tab.id == id)) return id;
    return widget.tabs.isEmpty ? '' : widget.tabs.first.id;
  }

  void _selectTab(String id) {
    if (id == _selectedTabId) return;
    setState(() => _selectedTabId = id);
    widget.onTabChanged?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;

    return Container(
      key: const ValueKey('reader-panel'),
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          if (widget.showHandle)
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.space8,
                bottom: AppSpacing.space4,
              ),
              child: Container(
                key: const ValueKey('reader-panel-handle'),
                width: 36,
                height: 4,
                color: outline,
              ),
            ),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space4,
                  ),
                  child: Row(
                    children: [
                      for (final tab in widget.tabs)
                        _ReaderPanelTabButton(
                          buttonKey: ValueKey('reader-panel-tab-${tab.id}'),
                          tab: tab,
                          selected: tab.id == _selectedTabId,
                          onPressed: () => _selectTab(tab.id),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('reader-panel-close'),
                tooltip: 'Close panel',
                onPressed: widget.onClose,
                icon: const WiseIcon(WiseIcons.close, size: 20),
                color: foreground,
              ),
            ],
          ),
          Divider(height: 1, thickness: AppBorders.width, color: outline),
          Expanded(
            child: widget.tabs.isEmpty
                ? const SizedBox.shrink()
                : widget.builder(context, _selectedTabId),
          ),
        ],
      ),
    );
  }
}

class _ReaderPanelTabButton extends StatelessWidget {
  const _ReaderPanelTabButton({
    required this.buttonKey,
    required this.tab,
    required this.selected,
    required this.onPressed,
  });

  final Key buttonKey;
  final ReaderPanelTabInfo tab;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      child: TextButton.icon(
        key: buttonKey,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: selected ? foreground : muted,
          backgroundColor: selected
              ? foreground.withValues(alpha: 0.1)
              : Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space8),
          textStyle: AppTypography.small.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        icon: WiseIcon(tab.icon, size: 18),
        label: Text(tab.label),
      ),
    );
  }
}
