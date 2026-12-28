import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/library_query.dart';
import '../../domain/library_sort.dart';
import '../../domain/reading_status_filter.dart';
import 'reading_status_button.dart';

/// Search, sort and status controls above the shelf.
class LibraryToolbar extends StatelessWidget {
  const LibraryToolbar({
    super.key,
    required this.searchController,
    required this.query,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSortChanged,
    required this.onFilterChanged,
    this.collapsed = false,
  });

  final TextEditingController searchController;
  final LibraryQuery query;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<LibrarySort> onSortChanged;
  final ValueChanged<ReadingStatusFilter> onFilterChanged;

  /// Whether compact layouts should hide the filter row while scrolling down.
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;
    final hideFilters = compact && collapsed;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final search = _SearchField(
      controller: searchController,
      query: query,
      compact: compact,
      onChanged: onSearchChanged,
      onClear: onClearSearch,
    );
    final sort = _SortControl(
      sort: query.sort,
      compact: compact,
      onChanged: onSortChanged,
    );

    Widget filterButton(ReadingStatusFilter filter) {
      return _FilterButton(
        filter: filter,
        selected: query.filter == filter,
        compact: compact,
        onTap: () => onFilterChanged(filter),
      );
    }

    final filters = compact
        ? Row(
            key: const ValueKey('library-filter-row'),
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final filter in ReadingStatusFilter.values)
                filterButton(filter),
            ],
          )
        : Wrap(
            key: const ValueKey('library-filter-wrap'),
            spacing: AppSpacing.space12,
            runSpacing: AppSpacing.space8,
            children: [
              for (final filter in ReadingStatusFilter.values)
                filterButton(filter),
            ],
          );

    return Padding(
      key: const ValueKey('library-toolbar'),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.space16,
        compact ? AppSpacing.space4 : AppSpacing.space16,
        AppSpacing.space16,
        compact ? AppSpacing.space4 : AppSpacing.space12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact)
            Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: AppSpacing.space8),
                sort,
              ],
            )
          else
            Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: AppSpacing.space16),
                sort,
              ],
            ),
          AnimatedSize(
            duration: reduceMotion ? Duration.zero : AppMotion.normal,
            curve: AppMotion.curve,
            alignment: Alignment.topCenter,
            child: hideFilters
                ? const SizedBox(width: double.infinity, height: 0)
                : Padding(
                    padding: EdgeInsets.only(
                      top: compact ? AppSpacing.space8 : AppSpacing.space12,
                    ),
                    child: filters,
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
    return ReadingStatusCircleButton(
      buttonKey: ValueKey('library-filter-${filter.name}'),
      iconBuilder: (size, color) =>
          readingStatusFilterIcon(filter, size: size, color: color),
      label: filter.label.toUpperCase(),
      selected: selected,
      size: compact ? 36 : 40,
      onTap: onTap,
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
  });

  final TextEditingController controller;
  final LibraryQuery query;
  final bool compact;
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
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppTypography.body.copyWith(color: foreground),
      decoration: InputDecoration(
        hintText: 'Search title, subtitle or author',
        hintStyle: AppTypography.small.copyWith(color: muted),
        prefixIcon: WiseIcon(WiseIcons.search, size: compact ? 16 : 18, color: muted),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return PopupMenuButton<LibrarySort>(
      key: const ValueKey('library-sort-menu'),
      tooltip: 'Sort library',
      onSelected: onChanged,
      color: theme.scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      itemBuilder: (context) => [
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
      ],
      child: Container(
        constraints: BoxConstraints(
          minWidth: compact ? 44 : 0,
          minHeight: compact ? 44 : 48,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.space8 : AppSpacing.space12,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: outline, width: AppBorders.width),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              WiseIcon(WiseIcons.sort, size: 18, color: foreground)
            else ...[
              Text(
                'Sort: ${_labelFor(sort)}',
                style: AppTypography.meta.copyWith(
                  color: foreground,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: AppSpacing.space4),
            ],
            if (!compact) WiseIcon(WiseIcons.chevronDown, size: 16, color: muted),
          ],
        ),
      ),
    );
  }
}
