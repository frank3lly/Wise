import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../domain/reader_preferences.dart';

/// Reads and writes the single local EPUB reading preferences row.
class ReaderPreferencesRepository {
  ReaderPreferencesRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Returns the stored preferences, or the defaults when no row exists.
  Future<ReaderPreferences> getOrDefault() async {
    final row =
        await (_db.select(_db.readerPreferencesEntries)
              ..where((preferences) => preferences.id.equals(1))
              ..limit(1))
            .getSingleOrNull();
    return row == null ? ReaderPreferences.defaults : _fromRow(row);
  }

  /// Watches preferences, emitting defaults until the first row is stored.
  Stream<ReaderPreferences> watch() {
    return (_db.select(_db.readerPreferencesEntries)
          ..where((preferences) => preferences.id.equals(1))
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? ReaderPreferences.defaults : _fromRow(row));
  }

  /// Upserts the preferences row and updates [ReaderPreferencesRow.updatedAt].
  Future<void> save(ReaderPreferences preferences) async {
    final now = _clock();
    await _db
        .into(_db.readerPreferencesEntries)
        .insertOnConflictUpdate(
          ReaderPreferencesEntriesCompanion(
            id: const Value(1),
            fontSize: Value(preferences.fontSize),
            lineHeight: Value(preferences.lineHeight),
            margin: Value(preferences.margin),
            theme: Value(preferences.theme),
            updatedAt: Value(now),
          ),
        );
  }

  ReaderPreferences _fromRow(ReaderPreferencesRow row) {
    return ReaderPreferences(
      fontSize: row.fontSize,
      lineHeight: row.lineHeight,
      margin: row.margin,
      theme: row.theme,
    );
  }
}

/// Provides the local reading preferences repository.
final readerPreferencesRepositoryProvider =
    Provider<ReaderPreferencesRepository>((ref) {
      return ReaderPreferencesRepository(ref.watch(appDatabaseProvider));
    });

/// Watches the local EPUB reading preferences.
final readerPreferencesProvider = StreamProvider<ReaderPreferences>((ref) {
  return ref.watch(readerPreferencesRepositoryProvider).watch();
});
