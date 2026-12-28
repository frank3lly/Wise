import 'dart:io';

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/app/app.dart';
import 'package:wise/app/splash_screen.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/core/database/database_providers.dart';
import 'package:wise/design/brand_marks.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late Directory root;

  setUp(() async {
    database = openTestDatabase();
    root = await Directory.systemTemp.createTemp('wise_app_');
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Widget buildApp({Duration splashDuration = Duration.zero}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        bookStorageProvider.overrideWith((ref) => BookStorage(root)),
        splashMinDurationProvider.overrideWithValue(splashDuration),
      ],
      child: const WiseApp(),
    );
  }

  testWidgets('starts on the Library section and navigates to Statistics', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsWidgets);
    expect(find.text('No books yet.'), findsOneWidget);
    expect(find.byType(WiseMark), findsOneWidget);
    expect(find.text('WISE'), findsOneWidget);
    expect(find.text('W'), findsNothing);
    expect(find.text('01'), findsNothing);
    expect(find.byKey(const ValueKey('app-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('shell-breadcrumb')), findsNothing);

    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.text('STATISTICS'), findsOneWidget);
    expect(find.text('No reading time yet.'), findsOneWidget);
    expect(find.text('Open a book to start counting.'), findsOneWidget);
    for (final index in ['01', '02', '03', '04']) {
      expect(find.text(index), findsNothing);
    }
  });

  testWidgets('shows the loading screen first, then the library', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(splashDuration: const Duration(milliseconds: 600)),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('wise-splash')), findsOneWidget);
    expect(find.byKey(const ValueKey('wise-splash-android')), findsOneWidget);
    expect(find.text('ONE MORE PAGE.'), findsOneWidget);
    expect(find.text('No books yet.'), findsNothing);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wise-splash')), findsNothing);
    expect(find.text('No books yet.'), findsOneWidget);
  });

  testWidgets('uses the horizontal loading screen lockup on Windows', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const WiseSplashScreen(),
      ),
    );

    expect(find.byKey(const ValueKey('wise-splash-windows')), findsOneWidget);
    expect(find.byKey(const ValueKey('wise-splash-android')), findsNothing);
    expect(find.text('WISE'), findsOneWidget);
    expect(find.text('ONE MORE PAGE.'), findsOneWidget);
  });

  testWidgets('reaches all four sections from the navigation', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    const sections = <String, String>{
      'Reading': 'Nothing open.',
      'Statistics': 'Open a book to start counting.',
      'Settings': 'Local only',
      'Library': 'No books yet.',
    };

    for (final entry in sections.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
    }
  });

  testWidgets('uses a rail on wide surfaces and a bottom bar on narrow ones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-shell-rail')), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.text('WISE'), findsOneWidget);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-shell-rail')), findsNothing);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reserves status bar space above the content on Android', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final titleTop = tester
        .getTopLeft(find.byKey(const ValueKey('section-title-library')))
        .dy;
    expect(titleTop, greaterThanOrEqualTo(44));
    expect(find.byKey(const ValueKey('app-top-bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
