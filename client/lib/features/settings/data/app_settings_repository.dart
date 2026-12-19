import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/app_settings.dart';

/// Reads and writes the optional single local app settings row.
class AppSettingsRepository {
  AppSettingsRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Returns stored settings, or the local-only defaults when absent.
  Future<AppSettings> get() async {
    final row =
        await (_db.select(_db.appSettingsEntries)
              ..where((settings) => settings.id.equals(1))
              ..limit(1))
            .getSingleOrNull();
    return row == null ? AppSettings.defaults : _fromRow(row);
  }

  /// Watches settings, emitting defaults until the first row is stored.
  Stream<AppSettings> watch() {
    return (_db.select(_db.appSettingsEntries)
          ..where((settings) => settings.id.equals(1))
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? AppSettings.defaults : _fromRow(row));
  }

  /// Validates and upserts the optional server address.
  ///
  /// Null, empty or whitespace-only input stores local-only mode. Invalid
  /// input throws [FormatException] without writing.
  Future<void> saveServerUrl(String? raw) async {
    final normalized = normalizeServerUrl(raw);
    final now = _clock().toUtc();
    await _db
        .into(_db.appSettingsEntries)
        .insertOnConflictUpdate(
          AppSettingsEntriesCompanion(
            id: const Value(1),
            serverUrl: Value<String?>(normalized),
            updatedAt: Value(now),
          ),
        );
  }

  AppSettings _fromRow(AppSettingsRow row) {
    final stored = row.serverUrl;
    if (stored == null) return AppSettings.defaults;
    final normalized = normalizeServerUrl(stored);
    if (normalized == null) {
      throw const FormatException('The stored server address is invalid.');
    }
    return AppSettings(serverUrl: normalized);
  }
}

/// Provides the local app settings repository.
final appSettingsRepositoryProvider = Provider<AppSettingsRepository>((ref) {
  return AppSettingsRepository(ref.watch(appDatabaseProvider));
});

/// Watches the local app settings.
final appSettingsProvider = StreamProvider<AppSettings>((ref) {
  return ref.watch(appSettingsRepositoryProvider).watch();
});
