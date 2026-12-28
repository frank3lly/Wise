import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/wise_icons.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/data/book_storage.dart';
import 'package:wise/features/library/data/library_providers.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/data/dictionary_service.dart';
import 'package:wise/features/reading/data/translation_service.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_selection.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';
import 'package:wise/features/reading/presentation/reader_providers.dart';
import 'package:wise/features/reading/presentation/reader_screen.dart';
import 'package:wise/features/reading/presentation/highlight_colors.dart';
import 'package:wise/features/reading/presentation/widgets/reader_highlights_panel.dart';

import '../../../helpers/fake_dictionary_service.dart';
import '../../../helpers/fake_translation_service.dart';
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
  late FakeDictionaryService dictionaryService;
  late FakeTranslationService translationService;
  List<Highlight> renderedHighlights = [];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wise_highlights_');
    storage = BookStorage(root);
    database = openTestDatabase();
    clock = TestClock();
    repository = BookRepository(database, clock: clock.call);
    readerRepository = ReaderRepository(database, clock: clock.call);
    fake = FakeReaderDocumentController();
    dictionaryService = FakeDictionaryService();
    translationService = FakeTranslationService();
    renderedHighlights = [];
  });

  tearDown(() async {
    if (!fake.disposed) fake.dispose();
    await database.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<void> seedBook() async {
    await repository.insertImportedBook(
      id: 'book',
      title: 'The Quiet Slope',
      authors: const ['Ada Lovelace'],
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 100,
      filePath: 'books/book.pdf',
    );
    final file = storage.resolve('books/book.pdf');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
  }

  PdfLocator locator(int page) {
    return PdfLocator(
      page: page,
      offsetX: 0.1,
      offsetY: 0.2,
      zoom: 1,
      rects: [NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.05)],
    );
  }

  ReaderSelectionRange selectionRange({
    required int page,
    required String text,
    bool withRects = true,
  }) {
    return ReaderSelectionRange(
      locator: PdfLocator(
        page: page,
        offsetX: 0.05,
        offsetY: 0.1,
        zoom: 1,
        rects: withRects
            ? [
                NormalizedRect(x: 0.2, y: 0.1, width: 0.5, height: 0.05),
                NormalizedRect(x: 0.2, y: 0.2, width: 0.4, height: 0.05),
              ]
            : const [],
      ),
      text: text,
    );
  }

  Widget readerApp() {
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
    return ProviderScope(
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
        dictionaryServiceProvider.overrideWithValue(dictionaryService),
        translationServiceProvider.overrideWithValue(translationService),
        readerSurfaceBuilderProvider.overrideWithValue(({
          required context,
          required controller,
          required filePath,
          required initialPageNumber,
          required highlights,
          required onHighlightTap,
          required onCreateHighlight,
          required onBack,
        }) {
          renderedHighlights = List.of(highlights);
          return ColoredBox(
            key: const ValueKey('fake-reader-surface'),
            color: Colors.black,
            child: Center(
              child: TextButton(
                key: const ValueKey('fake-highlight-tap'),
                onPressed: () {
                  if (controller.selection == null && highlights.isNotEmpty) {
                    onHighlightTap(highlights.last);
                  } else if (controller.selection == null &&
                      highlights.isEmpty) {
                    onCreateHighlight();
                  }
                },
                child: const Text('Fake PDF surface'),
              ),
            ),
          );
        }),
      ],
      child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    );
  }

  Future<void> pumpReader(
    WidgetTester tester, {
    Size size = const Size(800, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(readerApp());
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester, String tabId) async {
    await tester.tap(find.byKey(ValueKey('reader-action-$tabId')));
    await tester.pumpAndSettle();
  }

  Future<void> tapOutsidePopup(WidgetTester tester) async {
    final rect = tester.getRect(
      find.byKey(const ValueKey('fake-reader-surface')),
    );
    await tester.tapAt(Offset(rect.left + 20, rect.center.dy));
    await tester.pumpAndSettle();
  }

  test('maps the red highlight color and reads its wire value', () {
    expect(HighlightColor.fromWire('red'), HighlightColor.red);
    expect(highlightColorFor(HighlightColor.red), const Color(0xFFFF1744));
  });

  testWidgets('creates multi-page highlights immediately from the popup', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([
        selectionRange(page: 2, text: 'First line'),
        selectionRange(page: 5, text: 'Second line'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reader-copy-selection')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reader-dictionary-selection')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-copy-selection')),
        matching: find.byIcon(Icons.copy),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-dictionary-selection')),
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reader-translate-selection')),
        matching: find.byIcon(Icons.translate),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reader-clear-selection')), findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
    expect(
      find.byKey(const ValueKey('reader-selection-note-field')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('reader-selection-note-field')),
      '  Key idea  ',
    );
    await tester.tap(find.byKey(const ValueKey('reader-highlight-green')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
    expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
    expect(fake.clearSelectionCalls, greaterThanOrEqualTo(1));
    expect(find.text('Highlights 2'), findsOneWidget);
    expect(renderedHighlights, hasLength(2));

    final rows = await database.select(database.highlightEntries).get();
    expect(rows, hasLength(2));
    expect(rows.map((row) => row.color), everyElement(HighlightColor.green));
    expect(rows.map((row) => row.note), everyElement('Key idea'));
    expect(rows.map((row) => row.textContent), ['First line', 'Second line']);
    final firstLocator =
        ReadingLocator.decode(rows.first.locator) as PdfLocator;
    final secondLocator =
        ReadingLocator.decode(rows.last.locator) as PdfLocator;
    expect(firstLocator.page, 2);
    expect(firstLocator.offsetX, closeTo(0.2, 1e-9));
    expect(firstLocator.offsetY, closeTo(0.1, 1e-9));
    expect(firstLocator.rects, hasLength(2));
    expect(secondLocator.page, 5);
  });

  testWidgets('copying writes the selection text to the clipboard', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'Copy this line')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reader-copy-selection')));
    await tester.pumpAndSettle();

    expect(copied, 'Copy this line');
    expect(find.text('Copied'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
  });

  testWidgets('clearing the selection closes the selection popup', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'First line')]),
    );
    await tester.pumpAndSettle();
    await tapOutsidePopup(tester);

    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
    expect(fake.clearSelectionCalls, 1);
    expect(await database.select(database.highlightEntries).get(), isEmpty);
  });

  testWidgets('an invalid selection shows a message and no highlight', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([
        selectionRange(page: 2, text: 'No rects', withRects: false),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-highlight-yellow')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Select text to highlight'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(await database.select(database.highlightEntries).get(), isEmpty);
  });

  testWidgets('a failed highlight write keeps the selection', (tester) async {
    await seedBook();
    readerRepository = FailingHighlightRepository(database, clock: clock.call);
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'First line')]),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reader-selection-note-field')),
      'Keep this note',
    );
    await tester.tap(find.byKey(const ValueKey('reader-highlight-yellow')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('reader-selection-popup')),
      findsOneWidget,
    );
    expect(find.text('The highlight could not be saved.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('reader-selection-note-field')),
          )
          .controller!
          .text,
      'Keep this note',
    );
    expect(fake.clearSelectionCalls, 0);
    expect(await database.select(database.highlightEntries).get(), isEmpty);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapOutsidePopup(tester);
    expect(fake.clearSelectionCalls, greaterThanOrEqualTo(1));
    expect(find.byKey(const ValueKey('reader-selection-popup')), findsNothing);
  });

  testWidgets('dictionary icon shows loading and definitions', (tester) async {
    await seedBook();
    final pending = Completer<List<DictionaryLookupResult>>();
    dictionaryService.selectionHandler = (selection, language) {
      expect(selection, 'Copy this line');
      expect(language, isNull);
      return pending.future;
    };
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'Copy this line')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reader-dictionary-selection')));
    await tester.pump();
    expect(find.byKey(const ValueKey('dictionary-loading')), findsOneWidget);

    pending.complete(const [
      DictionaryLookupResult(
        term: 'copy',
        status: DictionaryLookupStatus.found,
        languageName: 'English',
        entries: [
          DictionaryEntry(
            partOfSpeech: 'Noun',
            definitions: ['A text prepared for printing.'],
          ),
        ],
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dictionary-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('dictionary-result')), findsOneWidget);
    expect(find.text('copy'), findsOneWidget);
    expect(find.text('ENGLISH'), findsOneWidget);
    expect(find.text('NOUN'), findsOneWidget);
    expect(find.text('A text prepared for printing.'), findsOneWidget);
  });

  testWidgets(
    'dictionary looks up up to four selected words in one scrollable popup',
    (tester) async {
      await seedBook();
      for (final word in ['home', 'of', 'the', 'free']) {
        dictionaryService.resultsByTerm[word] = DictionaryLookupResult(
          term: word,
          status: DictionaryLookupStatus.found,
          languageName: 'English',
          entries: [
            DictionaryEntry(
              partOfSpeech: 'Word',
              definitions: ['Meaning of $word.'],
            ),
          ],
        );
      }
      await pumpReader(tester, size: const Size(360, 800));
      fake.emitSelection(
        ReaderSelection([
          selectionRange(page: 2, text: 'home of the free land'),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('reader-dictionary-selection')),
      );
      await tester.pumpAndSettle();

      expect(dictionaryService.calls, [
        ('home', null),
        ('of', null),
        ('the', null),
        ('free', null),
      ]);
      expect(find.byKey(const ValueKey('dictionary-result')), findsOneWidget);
      for (final word in ['home', 'of', 'the', 'free']) {
        expect(find.text(word), findsOneWidget);
        expect(find.text('Meaning of $word.'), findsOneWidget);
      }
      expect(find.text('land'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dictionary offline state shows the connection message', (
    tester,
  ) async {
    await seedBook();
    dictionaryService.result = const DictionaryLookupResult(
      term: 'word',
      status: DictionaryLookupStatus.offline,
    );
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'word')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reader-dictionary-selection')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('dictionary-offline')), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is WiseIcon && widget.icon == WiseIcons.offline,
      ),
      findsOneWidget,
    );
    expect(
      find.text('To use this feature you need an internet connection.'),
      findsOneWidget,
    );
  });

  testWidgets('translate icon shows loading, result and copies text', (
    tester,
  ) async {
    await seedBook();
    final pending = Completer<TranslationResult>();
    translationService.handler = (text, source, target) {
      expect(text, 'home of the free');
      expect(source, 'en');
      expect(target, 'es');
      return pending.future;
    };
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'home of the free')]),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reader-translate-selection')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('reader-translate-selection')));
    await tester.pump();
    expect(find.byKey(const ValueKey('translate-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('translate-loading')), findsOneWidget);
    expect(find.text('home of the free'), findsWidgets);

    pending.complete(
      const TranslationResult(
        translatedText: 'hogar de los libres',
        sourceLanguage: 'en',
        targetLanguage: 'es',
        status: TranslationStatus.success,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('translate-result')), findsOneWidget);
    expect(find.text('hogar de los libres'), findsOneWidget);
    expect(find.text('SPANISH'), findsOneWidget);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('translate-copy')));
    await tester.pumpAndSettle();
    expect(copied, 'hogar de los libres');
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('translate dialog changes languages and handles offline/error', (
    tester,
  ) async {
    await seedBook();
    translationService.result = const TranslationResult(
      translatedText: 'Hello world',
      sourceLanguage: 'es',
      targetLanguage: 'en',
      status: TranslationStatus.success,
    );
    await pumpReader(tester);
    fake.emitSelection(
      ReaderSelection([selectionRange(page: 2, text: 'Hola mundo')]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-translate-selection')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('translate-target-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('French').last);
    await tester.pumpAndSettle();
    expect(translationService.calls.last, ('Hola mundo', 'en', 'fr'));

    translationService.result = const TranslationResult(
      translatedText: '',
      sourceLanguage: 'en',
      targetLanguage: 'de',
      status: TranslationStatus.offline,
    );
    await tester.tap(find.byKey(const ValueKey('translate-target-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('German').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('translate-offline')), findsOneWidget);
    expect(
      find.text('To use this feature you need an internet connection.'),
      findsOneWidget,
    );

    translationService.result = const TranslationResult(
      translatedText: '',
      sourceLanguage: 'en',
      targetLanguage: 'fr',
      status: TranslationStatus.error,
    );
    await tester.tap(find.byKey(const ValueKey('translate-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('translate-error')), findsOneWidget);
    expect(find.text('The translation could not be loaded.'), findsOneWidget);
  });

  testWidgets('highlights panel lists, edits and deletes highlights', (
    tester,
  ) async {
    await seedBook();
    await pumpReader(tester);
    await openPanel(tester, 'highlights');
    expect(find.byKey(const ValueKey('highlights-empty')), findsOneWidget);
    expect(
      find.text(
        'No highlights yet. Select text in the book and choose a color to save one.',
      ),
      findsOneWidget,
    );
    expect(find.text('Highlights 0'), findsOneWidget);

    final added = await readerRepository.addHighlights(
      bookId: 'book',
      drafts: [
        HighlightDraft(
          locator: locator(2),
          color: HighlightColor.yellow,
          text: 'First quote',
          note: 'A note',
        ),
        HighlightDraft(
          locator: locator(4),
          color: HighlightColor.blue,
          text: 'Second quote',
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('highlight-item-${added[0].id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('highlight-item-${added[1].id}')),
      findsOneWidget,
    );
    expect(find.text('First quote'), findsOneWidget);
    expect(find.text('A note'), findsOneWidget);
    expect(find.text('Highlights 2'), findsOneWidget);
    final mark = tester.widget<Container>(
      find.byKey(ValueKey('highlight-color-mark-${added[0].id}')),
    );
    final decoration = mark.decoration! as BoxDecoration;
    expect(decoration.color, highlightColorFor(HighlightColor.yellow));

    await tester.tap(find.byKey(ValueKey('highlight-edit-${added[0].id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit highlight'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('highlight-note-field')))
          .controller!
          .text,
      'A note',
    );
    await tester.tap(find.byKey(const ValueKey('highlight-color-pink')));
    await tester.enterText(
      find.byKey(const ValueKey('highlight-note-field')),
      '',
    );
    await tester.tap(find.byKey(const ValueKey('highlight-sheet-save')));
    await tester.pumpAndSettle();

    final editedRow = (await database.select(database.highlightEntries).get())
        .firstWhere((row) => row.id == added[0].id);
    expect(editedRow.color, HighlightColor.pink);
    expect(editedRow.note, isNull);
    expect(editedRow.textContent, 'First quote');
    expect(ReadingLocator.decode(editedRow.locator), added[0].locator);

    await tester.tap(find.byKey(ValueKey('highlight-delete-${added[1].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('highlight-item-${added[1].id}')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(ValueKey('highlight-delete-${added[1].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('highlight-delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('highlight-item-${added[1].id}')), findsNothing);
    expect(find.text('Highlights 1'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('highlight-edit-${added[0].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('highlight-sheet-delete')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('highlight-sheet-delete-confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('highlight-sheet')), findsNothing);
    expect(find.byKey(ValueKey('highlight-item-${added[0].id}')), findsNothing);
    expect(find.byKey(const ValueKey('highlights-empty')), findsOneWidget);
    expect(find.text('Highlights 0'), findsOneWidget);
  });

  testWidgets(
    'tapping a painted highlight opens the editor when no selection',
    (tester) async {
      await seedBook();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: locator(2),
            color: HighlightColor.green,
            text: 'Tap me',
          ),
        ],
      );
      await pumpReader(tester);
      expect(renderedHighlights, hasLength(1));

      await tester.tap(find.byKey(const ValueKey('fake-highlight-tap')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlight-sheet')), findsOneWidget);
      expect(find.text('Edit highlight'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('highlight-sheet-delete')),
        findsOneWidget,
      );
      expect(find.text('Tap me'), findsOneWidget);
      expect(added, hasLength(1));
    },
  );

  testWidgets(
    'highlights panel jumps to a highlight and closes compact sheet',
    (tester) async {
      await seedBook();
      final added = await readerRepository.addHighlights(
        bookId: 'book',
        drafts: [
          HighlightDraft(
            locator: locator(4),
            color: HighlightColor.blue,
            text: 'Jump target',
          ),
        ],
      );
      await pumpReader(tester, size: const Size(360, 800));
      await openPanel(tester, 'highlights');
      expect(
        find.byKey(ValueKey('highlight-jump-${added.single.id}')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(ValueKey('highlight-jump-${added.single.id}')),
      );
      await tester.pumpAndSettle();

      expect(fake.restoreCalls, contains(locator(4)));
      expect(find.byKey(const ValueKey('reader-panel-sheet')), findsNothing);
    },
  );

  testWidgets('highlights panel fits at 360, 800 and 1400 pixels', (
    tester,
  ) async {
    await seedBook();
    await readerRepository.addHighlights(
      bookId: 'book',
      drafts: [
        HighlightDraft(
          locator: locator(2),
          color: HighlightColor.pink,
          text:
              'A very long highlighted excerpt that should truncate or wrap '
              'without overflowing the panel at narrow widths.',
          note: 'A long note that is also shown below the excerpt in the list.',
        ),
      ],
    );
    await pumpReader(tester, size: const Size(360, 800));
    await openPanel(tester, 'highlights');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('reader-panel-close')));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    await openPanel(tester, 'highlights');
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('highlights panel shows loading and error states', (
    tester,
  ) async {
    readerRepository = PendingHighlightsRepository(database, clock: clock.call);
    final localFake = FakeReaderDocumentController();
    addTearDown(localFake.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerRepositoryProvider.overrideWithValue(readerRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 600,
              child: ReaderHighlightsPanel(
                bookId: 'book',
                controller: localFake,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('highlights-loading')), findsOneWidget);

    readerRepository = ErrorHighlightsRepository(database, clock: clock.call);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerRepositoryProvider.overrideWithValue(readerRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 600,
              child: ReaderHighlightsPanel(
                bookId: 'book',
                controller: localFake,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('highlights-error')), findsOneWidget);
  });
}

class FailingHighlightRepository extends ReaderRepository {
  FailingHighlightRepository(super.db, {super.clock});

  @override
  Future<List<Highlight>> addHighlights({
    required String bookId,
    required List<HighlightDraft> drafts,
  }) async {
    throw StateError('write failed');
  }
}

class PendingHighlightsRepository extends ReaderRepository {
  PendingHighlightsRepository(super.db, {super.clock});

  final Completer<List<Highlight>> _pending = Completer<List<Highlight>>();

  @override
  Stream<List<Highlight>> watchHighlights(String bookId) {
    return Stream<List<Highlight>>.fromFuture(_pending.future);
  }
}

class ErrorHighlightsRepository extends ReaderRepository {
  ErrorHighlightsRepository(super.db, {super.clock});

  @override
  Stream<List<Highlight>> watchHighlights(String bookId) {
    return Stream<List<Highlight>>.error(StateError('load failed'));
  }
}
