import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/settings/data/app_settings_repository.dart';
import 'package:wise/features/settings/domain/app_settings.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_preferences_repository.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';
import 'package:wise/features/settings/presentation/settings_screen.dart';

import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late DateTime fixedNow;
  late AppSettingsRepository repository;

  setUp(() {
    database = openTestDatabase();
    fixedNow = DateTime(2026, 12, 4, 12);
    repository = AppSettingsRepository(database, clock: () => fixedNow.toUtc());
  });

  tearDown(() => database.close());

  Widget app({AppSettingsRepository? settingsRepository}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        appSettingsRepositoryProvider.overrideWithValue(
          settingsRepository ?? repository,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: SettingsScreen()),
      ),
    );
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    Size size = const Size(800, 1000),
    AppSettingsRepository? settingsRepository,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(settingsRepository: settingsRepository));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  String statusText(WidgetTester tester) {
    return tester
        .widget<Text>(find.byKey(const ValueKey('settings-local-status')))
        .data!;
  }

  String fieldText(WidgetTester tester) {
    final field = tester.widget<TextFormField>(
      find.byKey(const ValueKey('settings-server-field')),
    );
    return field.controller!.text;
  }

  testWidgets('empty database shows local-only defaults and explanation', (
    tester,
  ) async {
    await pumpSettings(tester);

    expect(find.byKey(const ValueKey('settings-local-status')), findsOneWidget);
    expect(find.text('Local only'), findsOneWidget);
    expect(statusText(tester), 'Local only');
    expect(fieldText(tester), isEmpty);
    expect(find.textContaining('stay on this device'), findsOneWidget);
    expect(
      find.textContaining('statistics are computed locally'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Any server matching the Wise API works'),
      findsOneWidget,
    );
    expect(find.textContaining('nothing is sent yet'), findsOneWidget);
    expect(find.textContaining('Render'), findsNothing);
    expect(find.textContaining('onrender'), findsNothing);
    expect(find.text('https://your-server.example.com'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('settings-clear-server')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('settings-save-server')),
          )
          .onPressed,
      isNotNull,
    );
    expect(await database.select(database.appSettingsEntries).get(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saving an optional server URL normalizes it and persists after rebuild',
    (tester) async {
      await pumpSettings(tester);

      await tester.enterText(
        find.byKey(const ValueKey('settings-server-field')),
        '  HTTPS://Wise.OnRender.COM/  ',
      );
      await tester.tap(find.byKey(const ValueKey('settings-save-server')));
      await tester.pumpAndSettle();

      expect(statusText(tester), 'Server address saved');
      expect(fieldText(tester), 'https://wise.onrender.com');
      expect(
        await repository.get(),
        const AppSettings(serverUrl: 'https://wise.onrender.com'),
      );
      expect(
        find.byKey(const ValueKey('settings-save-message')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('settings-clear-server')),
            )
            .onPressed,
        isNotNull,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        app(
          settingsRepository: AppSettingsRepository(
            database,
            clock: () => fixedNow.toUtc(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(statusText(tester), 'Server address saved');
      expect(fieldText(tester), 'https://wise.onrender.com');
    },
  );

  testWidgets(
    'invalid input shows an error without overwriting the saved URL',
    (tester) async {
      await repository.saveServerUrl('https://wise.onrender.com');
      final before = await database
          .select(database.appSettingsEntries)
          .getSingle();
      await pumpSettings(tester);

      expect(statusText(tester), 'Server address saved');
      expect(fieldText(tester), 'https://wise.onrender.com');

      await tester.enterText(
        find.byKey(const ValueKey('settings-server-field')),
        'https://example.com/path?query=1',
      );
      await tester.tap(find.byKey(const ValueKey('settings-save-server')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('settings-server-error')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Enter an http:// or https:// address with a host'),
        findsOneWidget,
      );
      expect(statusText(tester), 'Server address saved');
      expect(fieldText(tester), 'https://example.com/path?query=1');
      expect(
        await repository.get(),
        const AppSettings(serverUrl: 'https://wise.onrender.com'),
      );
      final after = await database
          .select(database.appSettingsEntries)
          .getSingle();
      expect(after.serverUrl, before.serverUrl);
      expect(after.updatedAt, before.updatedAt);
    },
  );

  testWidgets('clear returns to local only and stores a null value', (
    tester,
  ) async {
    await repository.saveServerUrl('https://wise.onrender.com');
    await pumpSettings(tester);

    expect(statusText(tester), 'Server address saved');
    expect(fieldText(tester), 'https://wise.onrender.com');

    await tester.tap(find.byKey(const ValueKey('settings-clear-server')));
    await tester.pumpAndSettle();

    expect(statusText(tester), 'Local only');
    expect(fieldText(tester), isEmpty);
    expect(await repository.get(), AppSettings.defaults);
    final row = await database.select(database.appSettingsEntries).getSingle();
    expect(row.id, 1);
    expect(row.serverUrl, isNull);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('settings-clear-server')),
          )
          .onPressed,
      isNull,
    );
    expect(find.byKey(const ValueKey('settings-save-message')), findsOneWidget);
  });

  testWidgets('loading state shows the spinner', (tester) async {
    final pending = PendingSettingsRepository(database);
    addTearDown(pending.dispose);
    await pumpSettings(tester, settingsRepository: pending, settle: false);

    expect(find.byKey(const ValueKey('settings-loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Local only'), findsNothing);
  });

  testWidgets('read error shows retry and retry recovers to local only', (
    tester,
  ) async {
    final flaky = FlakySettingsRepository(
      database,
      clock: () => fixedNow.toUtc(),
    );
    await pumpSettings(tester, settingsRepository: flaky);

    expect(find.byKey(const ValueKey('settings-error')), findsOneWidget);
    expect(find.text('Settings could not be loaded.'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-retry')), findsOneWidget);
    expect(flaky.watchCalls, 1);

    await tester.tap(find.byKey(const ValueKey('settings-retry')));
    await tester.pumpAndSettle();

    expect(flaky.watchCalls, 2);
    expect(find.byKey(const ValueKey('settings-error')), findsNothing);
    expect(statusText(tester), 'Local only');
    expect(fieldText(tester), isEmpty);
  });

  testWidgets('save failure shows a quiet message without crashing', (
    tester,
  ) async {
    final failing = FailingSettingsRepository(
      database,
      clock: () => fixedNow.toUtc(),
    );
    await pumpSettings(tester, settingsRepository: failing);

    await tester.enterText(
      find.byKey(const ValueKey('settings-server-field')),
      'https://wise.onrender.com',
    );
    await tester.tap(find.byKey(const ValueKey('settings-save-server')));
    await tester.pumpAndSettle();

    expect(statusText(tester), 'Local only');
    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(await repository.get(), AppSettings.defaults);
    expect(tester.takeException(), isNull);
  });

  testWidgets('layouts and actions fit 360, 800 and 1400 logical pixels', (
    tester,
  ) async {
    await repository.saveServerUrl('https://wise.onrender.com');
    await pumpSettings(tester, size: const Size(360, 900));

    expect(tester.takeException(), isNull);
    for (final key in ['settings-save-server', 'settings-clear-server']) {
      final size = tester.getSize(find.byKey(ValueKey(key)));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    expect(find.byKey(const ValueKey('settings-server-field')), findsOneWidget);

    tester.view.physicalSize = const Size(800, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Local only'), findsNothing);
    expect(statusText(tester), 'Server address saved');
  });
  testWidgets('shows Reading, Storage and About panels with live local data', (
    tester,
  ) async {
    final books = BookRepository(database, clock: () => fixedNow.toUtc());
    await books.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 2048,
      filePath: 'books/book.pdf',
    );
    await pumpSettings(tester, size: const Size(800, 1000));

    expect(
      find.byKey(const ValueKey('settings-reading-panel')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-storage-panel')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-about-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-theme-picker')), findsOneWidget);
    expect(find.text('1 book · 2.0 KB'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.bySemanticsLabel('One more page.'), findsOneWidget);
    expect(find.textContaining('Render'), findsNothing);

    final readingRect = tester.getRect(
      find.byKey(const ValueKey('settings-reading-panel')),
    );
    final serverRect = tester.getRect(
      find.byKey(const ValueKey('settings-server-panel')),
    );
    expect(readingRect.left, lessThan(serverRect.left));

    await tester.tap(find.byKey(const ValueKey('settings-theme-sepia')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-font-size-22')));
    await tester.pumpAndSettle();
    final saved = await ReaderPreferencesRepository(
      database,
      clock: () => fixedNow.toUtc(),
    ).getOrDefault();
    expect(saved.theme, ReaderTheme.sepia);
    expect(saved.fontSize, 22);
    expect(tester.takeException(), isNull);
  });
}

class PendingSettingsRepository extends AppSettingsRepository {
  PendingSettingsRepository(super.db);

  final StreamController<AppSettings> _controller =
      StreamController<AppSettings>();

  Future<void> dispose() => _controller.close();

  @override
  Stream<AppSettings> watch() => _controller.stream;
}

class FlakySettingsRepository extends AppSettingsRepository {
  FlakySettingsRepository(super.db, {super.clock});

  int watchCalls = 0;

  @override
  Stream<AppSettings> watch() {
    watchCalls++;
    if (watchCalls == 1) {
      return Stream<AppSettings>.error(StateError('read failed'));
    }
    return super.watch();
  }
}

class FailingSettingsRepository extends AppSettingsRepository {
  FailingSettingsRepository(super.db, {super.clock});

  @override
  Future<void> saveServerUrl(String? raw) async {
    throw StateError('write failed');
  }
}
