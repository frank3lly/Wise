import 'reading_status.dart';

/// The status filter applied to the library shelf.
enum ReadingStatusFilter {
  all('All'),
  toRead('To read'),
  reading('Reading'),
  finished('Finished'),
  paused('Paused'),
  abandoned('Abandoned');

  const ReadingStatusFilter(this.label);

  final String label;

  /// The status this filter selects, or null for [all].
  ReadingStatus? get status => switch (this) {
    ReadingStatusFilter.all => null,
    ReadingStatusFilter.toRead => ReadingStatus.toRead,
    ReadingStatusFilter.reading => ReadingStatus.reading,
    ReadingStatusFilter.finished => ReadingStatus.finished,
    ReadingStatusFilter.paused => ReadingStatus.paused,
    ReadingStatusFilter.abandoned => ReadingStatus.abandoned,
  };

  static ReadingStatusFilter forStatus(ReadingStatus status) {
    return switch (status) {
      ReadingStatus.toRead => ReadingStatusFilter.toRead,
      ReadingStatus.reading => ReadingStatusFilter.reading,
      ReadingStatus.finished => ReadingStatusFilter.finished,
      ReadingStatus.paused => ReadingStatusFilter.paused,
      ReadingStatus.abandoned => ReadingStatusFilter.abandoned,
    };
  }
}
