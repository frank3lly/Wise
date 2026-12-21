import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/library_query.dart';
import '../../domain/library_sort.dart';
import '../../domain/reading_status_filter.dart';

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
  });

  final TextEditingController searchController;
  final LibraryQuery query;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<LibrarySort> onSortChanged;
  final ValueChanged<ReadingStatusFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;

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
          SizedBox(height: compact ? AppSpacing.space8 : AppSpacing.space12),
          if (compact)
            Column(
              key: const ValueKey('library-filter-grid'),
              children: [
                for (
                  var start = 0;
                  start < ReadingStatusFilter.values.length;
                  start += 3
                ) ...[
                  if (start > 0) const SizedBox(height: AppSpacing.space4),
                  Row(
                    children: [
                      for (var offset = 0; offset < 3; offset++) ...[
                        if (offset > 0)
                          const SizedBox(width: AppSpacing.space4),
                        Expanded(
                          child:
                              start + offset < ReadingStatusFilter.values.length
                              ? _FilterButton(
                                  filter: ReadingStatusFilter
                                      .values[start + offset],
                                  selected:
                                      query.filter ==
                                      ReadingStatusFilter.values[start +
                                          offset],
                                  compact: compact,
                                  onTap: () => onFilterChanged(
                                    ReadingStatusFilter.values[start + offset],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            )
          else
            Wrap(
              key: const ValueKey('library-filter-wrap'),
              spacing: AppSpacing.space8,
              runSpacing: AppSpacing.space8,
              children: [
                for (final filter in ReadingStatusFilter.values)
                  _FilterButton(
                    filter: filter,
                    selected: query.filter == filter,
                    compact: compact,
                    onTap: () => onFilterChanged(filter),
                  ),
              ],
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
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final label = filter.label.toUpperCase();

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? foreground : Colors.transparent,
        child: InkWell(
          key: ValueKey('library-filter-${filter.name}'),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 34 : 48),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? AppSpacing.space8 : AppSpacing.space12,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? foreground : outline,
                width: AppBorders.width,
              ),
            ),
            child: Text(
              label,
              style: AppTypography.meta.copyWith(
                color: selected ? theme.scaffoldBackgroundColor : muted,
                fontSize: compact ? 9 : 10,
                letterSpacing: compact ? 0.6 : 1.0,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
        prefixIcon: Icon(Icons.search, size: compact ? 16 : 18, color: muted),
        prefixIconConstraints: compact
            ? const BoxConstraints(minWidth: 36, minHeight: 36)
            : null,
        suffixIcon: query.hasSearch
            ? IconButton(
                tooltip: 'Clear search',
                icon: Icon(Icons.close, size: 18, color: foreground),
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
              Icon(Icons.sort, size: 18, color: foreground)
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
            if (!compact) Icon(Icons.arrow_drop_down, size: 16, color: muted),
          ],
        ),
      ),
    );
  }
}
