/// The reading state of a book.
enum ReadingStatus {
  toRead('to_read', 'To read'),
  reading('reading', 'Reading'),
  finished('finished', 'Finished'),
  paused('paused', 'Paused'),
  abandoned('abandoned', 'Abandoned');

  const ReadingStatus(this.wireValue, this.label);

  /// The value stored in the database and sent over the API.
  final String wireValue;

  /// The label shown in the interface.
  final String label;

  static ReadingStatus fromWire(String value) {
    for (final status in values) {
      if (status.wireValue == value) return status;
    }
    throw ArgumentError.value(value, 'value', 'Unknown reading status');
  }
}

/// Inactivity rules for books that are being read or are paused.
abstract final class ReadingStatusAutomation {
  /// A reading book becomes paused after this much inactivity.
  static const Duration pausedAfter = Duration(days: 14);

  /// An inactive reading or paused book becomes abandoned after this long.
  static const Duration abandonedAfter = Duration(days: 40);

  static ReadingStatus resolve({
    required ReadingStatus current,
    required DateTime now,
    DateTime? lastOpenedAt,
    DateTime? startedAt,
    DateTime? updatedAt,
  }) {
    switch (current) {
      case ReadingStatus.toRead:
      case ReadingStatus.finished:
      case ReadingStatus.abandoned:
        return current;
      case ReadingStatus.reading:
      case ReadingStatus.paused:
        final reference = lastOpenedAt ?? startedAt ?? updatedAt;
        if (reference == null) return current;
        final inactive = now.toUtc().difference(reference.toUtc());
        if (inactive > abandonedAfter) return ReadingStatus.abandoned;
        if (current == ReadingStatus.reading && inactive > pausedAfter) {
          return ReadingStatus.paused;
        }
        return current;
    }
  }
}
