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
