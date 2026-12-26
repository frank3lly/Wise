import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';

import '../../../helpers/fake_reader.dart';
import '../../../helpers/reading_session_tracker_test_support.dart';
import '../../../helpers/test_database.dart';

void main() {
  late Directory root;
  late BookStorage storage;
  late AppDatabase database;
  late TestClock clock;
  late BookRepository repository;
  late ReaderRepository readerRepository;
  late FakeReaderDocumentController fake;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_reader_controls_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    readerRepository = ReaderRepository(database, clock: clock.call);
    fake = FakeReaderDocumentController(pageCount: 12);
    final relativePath = 'books/book.pdf';
    await repository.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      authors: const ['Ada Lovelace'],
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 100,
      pageCount: 12,
      filePath: relativePath,
    );
    final file = storage.resolve(relativePath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
  });

  tearDown(() async {
    if (!fake.disposed) fake.dispose();
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> pumpReader(
    WidgetTester tester, {
    Size size = const Size(800, 900),
    TargetPlatform? platform,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/reader/book',
      routes: [
        GoRoute(
          path: '/reader/:bookId',
          builder: (context, state) =>
              ReaderScreen(bookId: state.pathParameters['bookId']!),
        ),
        GoRoute(
          path: '/library',
          builder: (context, state) =>
              const Scaffold(body: Text('Library route')),
        ),
        GoRoute(
          path: '/library/:bookId',
          builder: (context, state) =>
              const Scaffold(body: Text('Details route')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(repository),
          bookStorageProvider.overrideWith((ref) => storage),
          readerRepositoryProvider.overrideWithValue(readerRepository),
          readingSessionTrackerFactoryProvider.overrideWithValue(
            createTestSessionTrackerFactory(clock: clock.call),
          ),
          readerDocumentControllerFactoryProvider.overrideWithValue(
            (book, filePath) => fake,
          ),
          readerSurfaceBuilderProvider.overrideWithValue(
            ({
              required context,
              required controller,
              required filePath,
              required initialPageNumber,
              required highlights,
              required onHighlightTap,
              required onCreateHighlight,
              required onBack,
            }) => const FakeReaderSurface(),
          ),
        ],
        child: MaterialApp.router(
          theme: platform == null
              ? AppTheme.dark
              : AppTheme.dark.copyWith(platform: platform),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Windows controls overlay the surface and auto-hide', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.windows);
    final surface = find.byKey(const ValueKey('fake-reader-surface'));
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-action-zen')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
    final before = tester.getRect(surface);
    expect(before.height, tester.view.physicalSize.height);

    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(tester.getRect(surface), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows edge hover reveals controls and keeps them visible', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.windows);
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: const Offset(400, 450));
    addTearDown(gesture.removePointer);
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);

    await gesture.moveTo(const Offset(400, 8));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);

    await gesture.moveTo(const Offset(400, 450));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);

    await gesture.moveTo(const Offset(400, 892));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);

    await gesture.moveTo(const Offset(400, 450));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android center tap toggles overlaid controls without Zen', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.android);
    final surface = find.byKey(const ValueKey('fake-reader-surface'));
    expect(find.byKey(const ValueKey('reader-action-zen')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
    final before = tester.getRect(surface);
    expect(
      find.byKey(const ValueKey('reader-cover-thumbnail')),
      findsOneWidget,
    );

    await tester.tapAt(before.center);
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(tester.getRect(surface), before);

    await tester.tapAt(before.center);
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(tester.getRect(surface), before);

    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);

    await tester.tapAt(before.center);
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);

    expect(fake.goToPageCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android header shows the cover instead of the book title', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.android);
    expect(
      find.byKey(const ValueKey('reader-cover-thumbnail')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-top-bar')),
        matching: find.byKey(const ValueKey('reader-book-title')),
      ),
      findsNothing,
    );

    await pumpReader(tester, platform: TargetPlatform.windows);
    expect(
      find.byKey(const ValueKey('reader-cover-thumbnail')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reader-book-title')), findsOneWidget);
  });

  testWidgets('tapping the reader cover opens book details', (tester) async {
    await pumpReader(tester, platform: TargetPlatform.android);
    await tester.tap(find.byKey(const ValueKey('reader-cover-button')));
    await tester.pumpAndSettle();
    expect(find.text('Details route'), findsOneWidget);
  });

  testWidgets('Windows cover and title both open book details', (tester) async {
    await pumpReader(tester, platform: TargetPlatform.windows);
    expect(
      find.byKey(const ValueKey('reader-cover-thumbnail')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reader-book-title')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reader-cover-button')));
    await tester.pumpAndSettle();
    expect(find.text('Details route'), findsOneWidget);
  });

  testWidgets('compact controls still fit while overlaid', (tester) async {
    await pumpReader(
      tester,
      size: const Size(360, 800),
      platform: TargetPlatform.windows,
    );
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
  });
}
