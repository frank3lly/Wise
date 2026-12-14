import 'package:drift/native.dart';
import 'package:wise/core/database/app_database.dart';

/// Opens an isolated in-memory database for repository tests.
AppDatabase openTestDatabase() => AppDatabase(NativeDatabase.memory());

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
