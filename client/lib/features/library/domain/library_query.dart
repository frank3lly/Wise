import 'library_sort.dart';
import 'reading_status_filter.dart';

/// The search, sort and filter state owned by the library screen.
class LibraryQuery {
  const LibraryQuery({
    this.search = '',
    this.sort = LibrarySort.recent,
    this.filter = ReadingStatusFilter.all,
  });

  final String search;
  final LibrarySort sort;
  final ReadingStatusFilter filter;

  bool get hasSearch => search.trim().isNotEmpty;
  bool get isDefault =>
      !hasSearch &&
      sort == LibrarySort.recent &&
      filter == ReadingStatusFilter.all;

  LibraryQuery copyWith({
    String? search,
    LibrarySort? sort,
    ReadingStatusFilter? filter,
  }) {
    return LibraryQuery(
      search: search ?? this.search,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is LibraryQuery &&
        other.search == search &&
        other.sort == sort &&
        other.filter == filter;
  }

  @override
  int get hashCode => Object.hash(search, sort, filter);
}
