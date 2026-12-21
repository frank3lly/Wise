import 'dart:io';

import 'package:flutter/services.dart';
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
import 'package:wise/features/reading/domain/reading_locator.dart';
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
    root = await Directory.systemTemp.createTemp('wise_zen_');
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

  testWidgets('Zen button hides chrome and the restore control exits it', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.windows);
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-action-zen')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-action-zen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-reader-surface')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('reader-zen-exit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
  });

  testWidgets('Z toggles Zen and Esc exits while tracking stays running', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.windows);
    clock.advance(const Duration(seconds: 10));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsOneWidget);

    fake.emitPosition(PdfLocator(page: 3, offsetX: 0, offsetY: 0, zoom: 1));
    await tester.pump();
    clock.advance(const Duration(seconds: 5));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('reader-back')));
    await tester.pumpAndSettle();
    expect(find.text('Library route'), findsOneWidget);
    final sessions = await readerRepository.getProgress('book');
    expect(sessions!.percent, closeTo(3 / 12, 1e-9));
  });

  testWidgets('Android double tap center toggles Zen without an icon', (
    tester,
  ) async {
    await pumpReader(tester, platform: TargetPlatform.android);
    final surface = find.byKey(const ValueKey('fake-reader-surface'));

    final center = tester.getRect(surface).center;
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);

    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
    expect(fake.goToPageCalls, isEmpty);
    expect(fake.clearSelectionCalls, greaterThan(0));
    expect(tester.takeException(), isNull);

    final zenCenter = tester.getRect(surface).center;
    await tester.tapAt(zenCenter);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(zenCenter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-controls')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsNothing);
    expect(fake.goToPageCalls, isEmpty);
  });

  testWidgets('compact Zen mode provides the floating restore control', (
    tester,
  ) async {
    await pumpReader(
      tester,
      size: const Size(360, 800),
      platform: TargetPlatform.windows,
    );
    await tester.tap(find.byKey(const ValueKey('reader-action-zen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-top-bar')), findsNothing);
    expect(find.byKey(const ValueKey('reader-controls')), findsNothing);
    expect(find.byKey(const ValueKey('reader-zen-exit')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
