/// One immutable measured reading segment for a single book.
class ReadingSession {
  factory ReadingSession({
    required String id,
    required String bookId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    String? deviceId,
  }) {
    if (endedAt.isBefore(startedAt)) {
      throw ArgumentError.value(
        endedAt,
        'endedAt',
        'The segment cannot end before it starts.',
      );
    }
    if (durationSeconds < 0) {
      throw ArgumentError.value(
        durationSeconds,
        'durationSeconds',
        'The duration cannot be negative.',
      );
    }
    return ReadingSession._(
      id: id,
      bookId: bookId,
      startedAt: startedAt,
      endedAt: endedAt,
      durationSeconds: durationSeconds,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
      deviceId: deviceId,
    );
  }

  const ReadingSession._({
    required this.id,
    required this.bookId,
    required this.startedAt,
    required this.endedAt,
    required this.durationSeconds,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.deviceId,
  });

  /// Client UUID version 4 identifier.
  final String id;

  /// The book this reading segment belongs to.
  final String bookId;

  /// UTC start of the measured segment.
  final DateTime startedAt;

  /// UTC end of the measured segment.
  final DateTime endedAt;

  /// Whole seconds of active reading time, floored from the segment.
  final int durationSeconds;

  /// UTC time the row was written.
  final DateTime createdAt;

  /// UTC time the row was last changed.
  final DateTime updatedAt;

  /// Tombstone retained for contract compatibility. Sessions are append-only.
  final DateTime? deletedAt;

  /// Filled in when session sync exists.
  final String? deviceId;

  @override
  bool operator ==(Object other) {
    return other is ReadingSession &&
        other.id == id &&
        other.bookId == bookId &&
        other.startedAt == startedAt &&
        other.endedAt == endedAt &&
        other.durationSeconds == durationSeconds &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt &&
        other.deviceId == deviceId;
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    startedAt,
    endedAt,
    durationSeconds,
    createdAt,
    updatedAt,
    deletedAt,
    deviceId,
  );

  @override
  String toString() {
    return 'ReadingSession(id: $id, bookId: $bookId, '
        'startedAt: ${startedAt.toIso8601String()}, '
        'endedAt: ${endedAt.toIso8601String()}, '
        'durationSeconds: $durationSeconds)';
  }
}
