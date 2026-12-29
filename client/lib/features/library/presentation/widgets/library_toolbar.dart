import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/library_book.dart';
import '../../domain/library_query.dart';
import '../../domain/library_sort.dart';
import '../../domain/reading_status_filter.dart';
import 'continue_reading_card.dart';
import 'reading_status_button.dart';

/// Search, sort, status filters and the Continue Reading hero.
class LibraryToolbar extends StatefulWidget {
  const LibraryToolbar({
    super.key,
    required this.searchController,
    required this.query,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSortChanged,
    required this.onFilterChanged,
    this.collapsed = false,
    this.heroBook,
    this.onSearchExpand,
  });

  final TextEditingController searchController;
  final LibraryQuery query;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<LibrarySort> onSortChanged;
  final ValueChanged<ReadingStatusFilter> onFilterChanged;

  /// Whether compact layouts should collapse filters, search and hero inline.
  final bool collapsed;

  /// The book shown in the Continue Reading hero, when one is present.
  final LibraryBook? heroBook;

  /// Called when the collapsed search icon is tapped.
  final VoidCallback? onSearchExpand;

  @override
  State<LibraryToolbar> createState() => _LibraryToolbarState();
}

class _LibraryToolbarState extends State<LibraryToolbar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _collapseController;
  late final FocusNode _searchFocusNode;

  @override
  void initState() {
    super.initState();
    _searchFocusNode = FocusNode();
    _collapseController = AnimationController(
      vsync: this,
      duration: AppMotion.slow,
      value: widget.collapsed ? 1 : 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _collapseController.value = widget.collapsed ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(covariant LibraryToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.collapsed == widget.collapsed) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _collapseController.value = widget.collapsed ? 1 : 0;
      return;
    }
    _collapseController.animateTo(
      widget.collapsed ? 1 : 0,
      duration: AppMotion.slow,
      curve: AppMotion.curve,
    );
  }

  @override
  void dispose() {
    _collapseController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _expandSearch() {
    widget.onSearchExpand?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchFocusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;
    if (compact) return _buildCompact(context);
    return _buildWide(context);
  }

  Widget _buildWide(BuildContext context) {
    const searchRowHeight = 48.0;
    const rowGap = 12.0;
    const filterHeight = 40.0;
    const filterRowWidth = 300.0;
    const filterTop = searchRowHeight + rowGap;
    const filterBottom = filterTop + filterHeight;
    const heroGap = 12.0;
    const expandedHeroTop = filterBottom + heroGap;
    const expandedHeroHeight = 132.0;
    const inlineGap = 16.0;
    const inlineRowGap = 8.0;

    final theme = Theme.of(context);
    final heroBook = widget.heroBook;
    final search = _SearchField(
      controller: widget.searchController,
      query: widget.query,
      compact: false,
      focusNode: _searchFocusNode,
      onChanged: widget.onSearchChanged,
      onClear: widget.onClearSearch,
    );
    final sort = _SortControl(
      sort: widget.query.sort,
      compact: false,
      onChanged: widget.onSortChanged,
    );
    final filters = <Widget>[
      for (final filter in ReadingStatusFilter.values)
        _FilterButton(
          filter: filter,
          selected: widget.query.filter == filter,
          compact: false,
          onTap: () => widget.onFilterChanged(filter),
        ),
    ];

    return AnimatedBuilder(
      animation: _collapseController,
      builder: (context, _) {
        final t = _collapseController.value.clamp(0.0, 1.0);
        return Padding(
          key: const ValueKey('library-toolbar'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space16,
            AppSpacing.space16,
            AppSpacing.space16,
            AppSpacing.space12,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final filterWidth = math.min(filterRowWidth, width);
              final shareRow = width >= filterRowWidth * 2 + inlineGap;
              final collapsedHeroLeft = math.max(0.0, width - filterRowWidth);
              final collapsedHeroTop = shareRow
                  ? filterTop
                  : filterBottom + inlineRowGap;
              final collapsedHeight = shareRow
                  ? filterBottom
                  : collapsedHeroTop + filterHeight;
              final headerHeight = heroBook != null
                  ? _lerp(
                      expandedHeroTop + expandedHeroHeight,
                      collapsedHeight,
                      t,
                    )
                  : filterBottom;
              final heroRect = Rect.lerp(
                Rect.fromLTWH(0, expandedHeroTop, width, expandedHeroHeight),
                Rect.fromLTWH(
                  collapsedHeroLeft,
                  collapsedHeroTop,
                  filterWidth,
                  filterHeight,
                ),
                t,
              )!;

              return ClipRect(
                child: SizedBox(
                  height: headerHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        width: width,
                        height: searchRowHeight,
                        child: Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: AppSpacing.space16),
                            sort,
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: filterTop,
                        width: filterWidth,
                        height: filterHeight,
                        child: Row(
                          key: const ValueKey('library-filter-wrap'),
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: filters,
                        ),
                      ),
                      if (heroBook != null)
                        Positioned.fromRect(
                          rect: heroRect,
                          child: _MorphingHeroFrame(
                            book: heroBook,
                            progress: t,
                            expandedWidth: width,
                            expandedHeight: expandedHeroHeight,
                            outline: theme.colorScheme.outline,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildCompact(BuildContext context) {
    const controlHeight = 44.0;
    const gap = 8.0;
    const collapsedSearchWidth = 36.0;
    const sortWidth = 44.0;
    const filterHeight = 36.0;
    const filterTop = controlHeight + gap;
    const heroTop = filterTop + filterHeight + gap;
    const expandedHeroHeight = 104.0;
    const collapsedHeroInset = collapsedSearchWidth + gap + sortWidth + gap;

    final theme = Theme.of(context);
    final heroBook = widget.heroBook;
    final expandedHeight = heroBook != null
        ? heroTop + expandedHeroHeight
        : filterTop + filterHeight;

    return AnimatedBuilder(
      animation: _collapseController,
      builder: (context, _) {
        final t = _collapseController.value.clamp(0.0, 1.0);
        return Padding(
          key: const ValueKey('library-toolbar'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space16,
            AppSpacing.space4,
            AppSpacing.space16,
            AppSpacing.space4,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final expandedSearchWidth = math.max(
                0.0,
                width - gap - sortWidth,
              );
              final searchWidth = _lerp(
                expandedSearchWidth,
                collapsedSearchWidth,
                t,
              );
              final sortLeft = _lerp(
                width - sortWidth,
                collapsedSearchWidth + gap,
                t,
              );
              final headerHeight = _lerp(expandedHeight, controlHeight, t);
              final collapsedHeroWidth = math.max(
                0.0,
                width - collapsedHeroInset,
              );
              final heroRect = Rect.lerp(
                Rect.fromLTWH(0, heroTop, width, expandedHeroHeight),
                Rect.fromLTWH(
                  collapsedHeroInset,
                  0,
                  collapsedHeroWidth,
                  controlHeight,
                ),
                t,
              )!;

              return ClipRect(
                child: SizedBox(
                  height: headerHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        width: searchWidth,
                        height: controlHeight,
                        child: _CompactSearchControl(
                          width: searchWidth,
                          expandedWidth: expandedSearchWidth,
                          progress: t,
                          controller: widget.searchController,
                          query: widget.query,
                          focusNode: _searchFocusNode,
                          onChanged: widget.onSearchChanged,
                          onClear: widget.onClearSearch,
                          onExpand: _expandSearch,
                        ),
                      ),
                      Positioned(
                        left: sortLeft,
                        top: 0,
                        width: sortWidth,
                        height: controlHeight,
                        child: _SortControl(
                          sort: widget.query.sort,
                          compact: true,
                          onChanged: widget.onSortChanged,
                        ),
                      ),
                      if (t < 0.999)
                        Positioned(
                          left: 0,
                          top: filterTop,
                          width: width,
                          height: filterHeight,
                          child: Opacity(
                            opacity: (1 - t).clamp(0.0, 1.0),
                            child: IgnorePointer(
                              ignoring: t > 0.001,
                              child: Transform.translate(
                                offset: Offset(0, -8 * t),
                                child: Row(
                                  key: const ValueKey('library-filter-row'),
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    for (final filter
                                        in ReadingStatusFilter.values)
                                      _FilterButton(
                                        filter: filter,
                                        selected: widget.query.filter == filter,
                                        compact: true,
                                        onTap: () =>
                                            widget.onFilterChanged(filter),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (heroBook != null)
                        Positioned.fromRect(
                          rect: heroRect,
                          child: _MorphingHeroFrame(
                            book: heroBook,
                            progress: t,
                            expandedWidth: width,
                            expandedHeight: expandedHeroHeight,
                            outline: theme.colorScheme.outline,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

double _lerp(double start, double end, double t) => start + (end - start) * t;

class _CompactSearchControl extends StatelessWidget {
  const _CompactSearchControl({
    required this.width,
    required this.expandedWidth,
    required this.progress,
    required this.controller,
    required this.query,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    required this.onExpand,
  });

  final double width;
  final double expandedWidth;
  final double progress;
  final TextEditingController controller;
  final LibraryQuery query;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final t = progress.clamp(0.0, 1.0);

    if (t <= 0.001) {
      return _SearchField(
        controller: controller,
        query: query,
        compact: true,
        focusNode: focusNode,
        onChanged: onChanged,
        onClear: onClear,
      );
    }
    if (t >= 0.999) {
      return Tooltip(
        message: 'Search library',
        child: Semantics(
          button: true,
          label: 'Search library',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('library-search-icon'),
              onTap: onExpand,
              child: SizedBox(
                width: width,
                height: 44,
                child: Center(
                  child: WiseIcon(WiseIcons.search, size: 16, color: muted),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ClipRect(
      child: SizedBox(
        width: width,
        height: 44,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: expandedWidth,
              height: 44,
              child: Opacity(
                opacity: (1 - t).clamp(0.0, 1.0),
                child: IgnorePointer(
                  child: _SearchField(
                    controller: controller,
                    query: query,
                    compact: true,
                    focusNode: focusNode,
                    onChanged: onChanged,
                    onClear: onClear,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: 36,
              height: 44,
              child: Opacity(
                opacity: t,
                child: IgnorePointer(
                  child: Center(
                    child: WiseIcon(WiseIcons.search, size: 16, color: muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MorphingHeroFrame extends StatelessWidget {
  const _MorphingHeroFrame({
    required this.book,
    required this.progress,
    required this.expandedWidth,
    required this.expandedHeight,
    required this.outline,
  });

  final LibraryBook book;
  final double progress;
  final double expandedWidth;
  final double expandedHeight;
  final Color outline;

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);

    return Container(
      key: const ValueKey('library-continue-card'),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (t < 0.999)
            Opacity(
              opacity: (1 - t).clamp(0.0, 1.0),
              child: IgnorePointer(
                ignoring: t > 0.001,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: expandedWidth,
                  maxWidth: expandedWidth,
                  minHeight: expandedHeight,
                  maxHeight: expandedHeight,
                  child: ContinueReadingCard(
                    book: book,
                    keyPrefix: 'library',
                    buttonLabel: 'Resume',
                    buttonKey: const ValueKey('library-resume-book'),
                    embedded: true,
                  ),
                ),
              ),
            ),
          if (t > 0.001)
            Opacity(
              opacity: t,
              child: IgnorePointer(
                ignoring: t < 0.999,
                child: CompactContinueReadingCard(
                  book: book,
                  keyPrefix: 'library',
                  embedded: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.filter,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final ReadingStatusFilter filter;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;
    final size = compact ? 36.0 : 40.0;
    final iconSize = compact ? 23.0 : 24.0;
    final label = filter.label.toUpperCase();

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('library-filter-${filter.name}'),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Center(
                child: readingStatusFilterIcon(
                  filter,
                  size: iconSize,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.query,
    required this.compact,
    required this.onChanged,
    required this.onClear,
    this.focusNode,
  });

  final TextEditingController controller;
  final LibraryQuery query;
  final bool compact;
  final FocusNode? focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final border = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadii.none)),
      borderSide: BorderSide(color: outline, width: AppBorders.width),
    );

    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppTypography.body.copyWith(color: foreground),
      decoration: InputDecoration(
        hintText: 'Search title, subtitle or author',
        hintStyle: AppTypography.small.copyWith(color: muted),
        prefixIcon: WiseIcon(
          WiseIcons.search,
          size: compact ? 16 : 18,
          color: muted,
        ),
        prefixIconConstraints: compact
            ? const BoxConstraints(minWidth: 36, minHeight: 36)
            : null,
        suffixIcon: query.hasSearch
            ? IconButton(
                tooltip: 'Clear search',
                icon: WiseIcon(WiseIcons.close, size: 18, color: foreground),
                onPressed: onClear,
              )
            : null,
        isDense: true,
        filled: true,
        fillColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.space8 : AppSpacing.space12,
          vertical: compact ? AppSpacing.space8 : AppSpacing.space12,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: foreground, width: AppBorders.width),
        ),
      ),
    );
  }
}

class _SortControl extends StatelessWidget {
  const _SortControl({
    required this.sort,
    required this.compact,
    required this.onChanged,
  });

  final LibrarySort sort;
  final bool compact;
  final ValueChanged<LibrarySort> onChanged;

  String _labelFor(LibrarySort value) {
    return switch (value) {
      LibrarySort.recent => 'Recently read',
      LibrarySort.title => 'Title',
      LibrarySort.author => 'Author',
    };
  }

  List<PopupMenuEntry<LibrarySort>> _menuItems(Color foreground, Color muted) {
    return [
      for (final value in LibrarySort.values)
        PopupMenuItem<LibrarySort>(
          value: value,
          height: 48,
          child: Text(
            _labelFor(value),
            style: AppTypography.small.copyWith(
              color: value == sort ? foreground : muted,
              fontWeight: value == sort ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    if (compact) {
      return PopupMenuButton<LibrarySort>(
        key: const ValueKey('library-sort-menu'),
        tooltip: 'Sort library',
        onSelected: onChanged,
        color: theme.scaffoldBackgroundColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        itemBuilder: (context) => _menuItems(foreground, muted),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: WiseIcon(WiseIcons.sort, size: 20, color: foreground),
          ),
        ),
      );
    }

    return PopupMenuButton<LibrarySort>(
      key: const ValueKey('library-sort-menu'),
      tooltip: 'Sort library',
      onSelected: onChanged,
      color: theme.scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      itemBuilder: (context) => _menuItems(foreground, muted),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space12),
        decoration: BoxDecoration(
          border: Border.all(color: outline, width: AppBorders.width),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sort: ${_labelFor(sort)}',
              style: AppTypography.meta.copyWith(
                color: foreground,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(width: AppSpacing.space4),
            WiseIcon(WiseIcons.chevronDown, size: 16, color: muted),
          ],
        ),
      ),
    );
  }
}
