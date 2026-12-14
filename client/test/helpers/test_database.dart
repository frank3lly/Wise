import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:wise/core/database/app_database.dart';

/// Opens an isolated in-memory database for repository and widget tests.
///
/// Streams are closed synchronously so widget tests do not leave drift's
/// cleanup timers pending after the tree is disposed.
AppDatabase openTestDatabase() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

/// A controllable UTC clock for deterministic timestamp tests.
class TestClock {
  TestClock({DateTime? start})
    : current = start ?? DateTime.utc(2026, 1, 1, 12);

  DateTime current;

  DateTime call() => current;

  void advance([Duration duration = const Duration(minutes: 5)]) {
    current = current.add(duration);
  }
}
