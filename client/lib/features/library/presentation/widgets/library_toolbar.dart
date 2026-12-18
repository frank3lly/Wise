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
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final foreground = theme.colorScheme.onSurface;
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;

    final search = _SearchField(
      controller: searchController,
      query: query,
      onChanged: onSearchChanged,
      onClear: onClearSearch,
    );
    final sort = _SortControl(
      sort: query.sort,
      onChanged: onSortChanged,
    );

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
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: sort,
            ),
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
                    child: FilterChip(
                      selected: query.filter == filter,
                      showCheckmark: true,
                      checkmarkColor: foreground,
                      backgroundColor: Colors.transparent,
                      selectedColor: foreground.withValues(alpha: 0.14),
                      side: BorderSide(
                        color: query.filter == filter ? foreground : outline,
                        width: AppBorders.width,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(
                          Radius.circular(AppRadii.none),
                        ),
                      ),
                      label: Text(
                        '${filter.label} (${_countFor(filter)})',
                        style: AppTypography.small.copyWith(
                          color: foreground,
                          fontWeight: query.filter == filter
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      onSelected: (_) => onFilterChanged(filter),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;

    return SegmentedButton<LibrarySort>(
      segments: [
        for (final value in LibrarySort.values)
          ButtonSegment<LibrarySort>(
            value: value,
            label: Text(value.label),
          ),
      ],
      selected: {sort},
      onSelectionChanged: (selection) => onChanged(selection.first),
      showSelectedIcon: false,
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: outline, width: AppBorders.width),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(48, 42)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpacing.space12),
        ),
        textStyle: WidgetStatePropertyAll(AppTypography.small),
        visualDensity: VisualDensity.standard,
      ),
    );
  }
}
