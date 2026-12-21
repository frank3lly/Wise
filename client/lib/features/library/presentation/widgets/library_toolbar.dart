import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/library_query.dart';
import '../../domain/library_sort.dart';
import '../../domain/reading_status.dart';
import '../../domain/reading_status_filter.dart';

/// Search, sort and status controls above the shelf.
class LibraryToolbar extends StatelessWidget {
  const LibraryToolbar({
    super.key,
    required this.searchController,
    required this.query,
    required this.statusCounts,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSortChanged,
    required this.onFilterChanged,
  });

  final TextEditingController searchController;
  final LibraryQuery query;
  final Map<ReadingStatus, int>? statusCounts;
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
      onChanged: onSearchChanged,
      onClear: onClearSearch,
    );
    final sort = _SortControl(sort: query.sort, onChanged: onSortChanged);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space16,
        AppSpacing.space16,
        AppSpacing.space16,
        AppSpacing.space12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact) ...[
            search,
            const SizedBox(height: AppSpacing.space12),
            Align(alignment: Alignment.centerLeft, child: sort),
          ] else
            Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: AppSpacing.space16),
                sort,
              ],
            ),
          const SizedBox(height: AppSpacing.space12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in ReadingStatusFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.space8),
                    child: _FilterButton(
                      filter: filter,
                      selected: query.filter == filter,
                      count: _countFor(filter),
                      onTap: () => onFilterChanged(filter),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _countFor(ReadingStatusFilter filter) {
    final counts = statusCounts;
    if (counts == null) return 0;
    if (filter == ReadingStatusFilter.all) {
      return counts.values.fold(0, (total, count) => total + count);
    }
    return counts[filter.status] ?? 0;
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.filter,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final ReadingStatusFilter filter;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final label = filter.label.toUpperCase();
    final countText = count.toString().padLeft(2, '0');

    return Semantics(
      button: true,
      selected: selected,
      label: '$label $countText',
      child: Material(
        color: selected ? foreground : Colors.transparent,
        child: InkWell(
          key: ValueKey('library-filter-${filter.name}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? foreground : outline,
                width: AppBorders.width,
              ),
            ),
            child: Text(
              '$label $countText',
              style: AppTypography.meta.copyWith(
                color: selected ? theme.scaffoldBackgroundColor : muted,
                letterSpacing: 1.0,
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
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final LibraryQuery query;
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
        prefixIcon: Icon(Icons.search, size: 18, color: muted),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space12,
          vertical: AppSpacing.space12,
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
  const _SortControl({required this.sort, required this.onChanged});

  final LibrarySort sort;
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
            Icon(Icons.arrow_drop_down, size: 16, color: muted),
          ],
        ),
      ),
    );
  }
}
