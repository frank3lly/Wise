import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/application/reader_progress_controller.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

import '../../../helpers/fake_epub_reader.dart';
import '../../../helpers/fake_reader.dart';
import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late TestClock clock;
  late BookRepository bookRepository;
  late RecordingReaderRepository repository;
  late FakeReaderDocumentController document;
  late FakeTimerScheduler scheduler;

  setUp(() async {
    database = openTestDatabase();
    clock = TestClock();
    bookRepository = BookRepository(database, clock: clock.call);
    await bookRepository.insertImportedBook(
      id: 'book',
      title: 'Book',
      format: BookFormat.pdf,
      fileHash: 'a' * 64,
      fileSize: 100,
      filePath: 'books/book.pdf',
    );
    repository = RecordingReaderRepository(database, clock: clock.call);
    document = FakeReaderDocumentController(pageCount: 12);
    scheduler = FakeTimerScheduler();
  });

  tearDown(() async {
    if (!document.disposed) document.dispose();
    await database.close();
  });

  ReaderProgressController makeController() {
    return ReaderProgressController(
      bookId: 'book',
      repository: repository,
      document: document,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
    );
  }

  PdfLocator locator(int page, {double zoom = 1}) {
    return PdfLocator(page: page, offsetX: 0.1, offsetY: 0.2, zoom: zoom);
  }

  test(
    'restores saved progress before accepting or saving positions',
    () async {
      await repository.saveProgress(
        bookId: 'book',
        locator: locator(5, zoom: 1.5),
        percent: 5 / 12,
      );
      repository.saveCalls = 0;
      document.restoreGate = Completer<void>();
      final controller = makeController();

      await controller.load();
      expect(controller.initialPage, 5);
      controller.start();

      // The current page 1 from the document is ignored while restoring.
      document.emitPosition(locator(1));
      await pumpEventQueue();
      expect(scheduler.activeCount, 0);
      expect(controller.isRestoring, isTrue);
      expect(document.restoreCalls, [locator(5, zoom: 1.5)]);
      expect(
        (await repository.getProgress('book'))!.locator,
        locator(5, zoom: 1.5),
      );
      expect(repository.saveCalls, 0);

      document.restoreGate!.complete();
      await pumpEventQueue();
      expect(controller.isRestoring, isFalse);
      expect(repository.saveCalls, 0);

      document.emitPosition(locator(7));
      await pumpEventQueue();
      scheduler.fireLatest();
      await controller.flush();
      expect(repository.saveCalls, 1);
      expect((await repository.getProgress('book'))!.locator, locator(7));
      expect(scheduler.activeCount, 0);
      await controller.dispose();
    },
  );

  test('debounces rapid position changes', () async {
    final controller = makeController();
    await controller.load();
    controller.start();

    document.emitPosition(locator(2));
    document.emitPosition(locator(3));
    document.emitPosition(locator(4));
    await pumpEventQueue();
    expect(scheduler.activeCount, 1);
    expect(scheduler.latestActive.delay, const Duration(milliseconds: 500));

    scheduler.fireLatest();
    await controller.flush();
    expect(repository.saveCalls, 1);
    expect((await repository.getProgress('book'))!.locator, locator(4));
    expect(scheduler.activeCount, 0);
    await controller.dispose();
  });

  test('saves immediately after a page change or interaction end', () async {
    final controller = makeController();
    await controller.load();
    controller.start();

    document.emitPosition(locator(2));
    await pumpEventQueue();
    expect(scheduler.activeCount, 1);

    document.emitCommit();
    await pumpEventQueue();
    await controller.flush();
    expect(repository.saveCalls, 1);
    expect((await repository.getProgress('book'))!.locator, locator(2));
    expect(scheduler.activeCount, 0);
    await controller.dispose();
  });

  test('flushes pending progress when the app leaves the foreground', () async {
    final controller = makeController();
    await controller.load();
    controller.start();

    document.emitPosition(locator(3));
    await pumpEventQueue();
    controller.handleAppLifecycleState(AppLifecycleState.paused);
    await pumpEventQueue();
    await controller.flush();
    expect((await repository.getProgress('book'))!.locator, locator(3));
    expect(scheduler.activeCount, 0);

    document.emitPosition(locator(4));
    await pumpEventQueue();
    controller.handleAppLifecycleState(AppLifecycleState.inactive);
    await pumpEventQueue();
    await controller.flush();
    expect((await repository.getProgress('book'))!.locator, locator(4));

    document.emitPosition(locator(5));
    await pumpEventQueue();
    controller.handleAppLifecycleState(AppLifecycleState.detached);
    await pumpEventQueue();
    await controller.flush();
    expect((await repository.getProgress('book'))!.locator, locator(5));
    expect(scheduler.activeCount, 0);
    await controller.dispose();
  });

  test('flushes on dispose and leaves no pending timer or writes', () async {
    final controller = makeController();
    await controller.load();
    controller.start();

    document.emitPosition(locator(6));
    await pumpEventQueue();
    expect(scheduler.activeCount, 1);
    await controller.dispose();

    expect(repository.saveCalls, 1);
    expect((await repository.getProgress('book'))!.locator, locator(6));
    expect(scheduler.activeCount, 0);

    document.emitPosition(locator(8));
    await pumpEventQueue();
    expect(repository.saveCalls, 1);
    expect(scheduler.activeCount, 0);
  });

  test(
    'clamps an out-of-range saved page before restoring and saving',
    () async {
      await repository.saveProgress(
        bookId: 'book',
        locator: locator(99),
        percent: 0.99,
      );
      final controller = makeController();
      await controller.load();
      expect(controller.initialPage, 12);

      controller.start();
      await pumpEventQueue();
      expect(document.restoreCalls.single, locator(99).copyWith(page: 12));

      document.emitPosition(locator(50));
      await pumpEventQueue();
      scheduler.fireLatest();
      await controller.flush();
      final saved = await repository.getProgress('book');
      expect((saved!.locator as PdfLocator).page, 12);
      expect(saved.percent, 1);
      await controller.dispose();
    },
  );

  test('ignores invalid saved progress and starts at page 1', () async {
    await database
        .into(database.readingProgressEntries)
        .insert(
          ReadingProgressEntriesCompanion.insert(
            id: 'bad-progress',
            bookId: 'book',
            locator: 'not json',
            percent: 0.5,
            createdAt: clock.current,
            updatedAt: clock.current,
          ),
        );
    final controller = makeController();

    await controller.load();
    expect(controller.initialPage, 1);
    controller.start();
    await pumpEventQueue();
    expect(document.restoreCalls, isEmpty);

    document.emitPosition(locator(2));
    await pumpEventQueue();
    scheduler.fireLatest();
    await controller.flush();
    expect((await repository.getProgress('book'))!.locator, locator(2));
    await controller.dispose();
  });

  test('survives a failed save and retries on the next change', () async {
    repository.failuresRemaining = 1;
    final controller = makeController();
    await controller.load();
    controller.start();

    document.emitPosition(locator(2));
    await pumpEventQueue();
    scheduler.fireLatest();
    await controller.flush();
    expect(repository.saveCalls, 1);
    expect(controller.lastSaveError, isNotNull);
    expect(await repository.getProgress('book'), isNull);

    document.emitPosition(locator(3));
    await pumpEventQueue();
    scheduler.fireLatest();
    await controller.flush();
    expect(repository.saveCalls, 2);
    expect(controller.lastSaveError, isNull);
    expect((await repository.getProgress('book'))!.locator, locator(3));
    expect(scheduler.activeCount, 0);
    await controller.dispose();
  });

  EpubLocator epubLocator({
    String cfi = 'epubcfi(/6/2!/4/2)',
    int chapterIndex = 0,
    double scrollOffset = 0,
  }) {
    return EpubLocator(
      cfi: cfi,
      chapterIndex: chapterIndex,
      scrollOffset: scrollOffset,
    );
  }

  test(
    'EPUB progress restores through restore and saves after restore',
    () async {
      final epubDoc = FakeEpubDocumentController(isReady: true);
      final saved = epubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3);
      await repository.saveProgress(
        bookId: 'book',
        locator: saved,
        percent: 0.2,
      );
      repository.saveCalls = 0;
      epubDoc.restoreGate = Completer<void>();
      final controller = ReaderProgressController(
        bookId: 'book',
        repository: repository,
        document: epubDoc,
        timerScheduler: scheduler.schedule,
        clock: clock.call,
      );
      await controller.load();
      expect(controller.initialPage, 1);
      controller.start();
      await pumpEventQueue();
      expect(controller.isRestoring, isTrue);
      expect(epubDoc.restoreCalls, [saved]);
      expect(repository.saveCalls, 0);

      epubDoc.restoreGate!.complete();
      await pumpEventQueue();
      expect(controller.isRestoring, isFalse);
      expect(repository.saveCalls, 0);

      final next = epubLocator(cfi: 'epubcfi(/6/10!/4/2)', chapterIndex: 4);
      epubDoc.emitPosition(locator: next, percent: 0.7);
      await pumpEventQueue();
      scheduler.fireLatest();
      await controller.flush();
      expect(repository.saveCalls, 1);
      expect((await repository.getProgress('book'))!.locator, next);
      expect((await repository.getProgress('book'))!.percent, 0.7);

      epubDoc.emitCommit();
      await pumpEventQueue();
      expect(repository.saveCalls, 1);
      await controller.dispose();
      epubDoc.dispose();
    },
  );

  test('EPUB locators are not page-clamped and percent is clamped', () async {
    final epubDoc = FakeEpubDocumentController(isReady: true);
    final saved = epubLocator(
      cfi: 'epubcfi(/6/4!/4/2)',
      chapterIndex: 99,
      scrollOffset: 12.5,
    );
    await repository.saveProgress(bookId: 'book', locator: saved, percent: 0.4);
    repository.saveCalls = 0;
    final controller = ReaderProgressController(
      bookId: 'book',
      repository: repository,
      document: epubDoc,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
    );
    await controller.load();
    expect(controller.initialPage, 1);
    controller.start();
    await pumpEventQueue();
    expect(epubDoc.restoreCalls, [saved]);

    epubDoc.emitPosition(locator: saved, percent: 5.0);
    await pumpEventQueue();
    scheduler.fireLatest();
    await controller.flush();
    var progress = await repository.getProgress('book');
    expect(progress!.locator, saved);
    expect(progress.percent, 1.0);

    epubDoc.emitPosition(locator: saved, percent: -2);
    await pumpEventQueue();
    scheduler.fireLatest();
    await controller.flush();
    progress = await repository.getProgress('book');
    expect(progress!.locator, saved);
    expect(progress.percent, 0.0);
    await controller.dispose();
    epubDoc.dispose();
  });

  test(
    'invalid EPUB restore starts at the beginning and keeps reading',
    () async {
      final epubDoc = FakeEpubDocumentController(isReady: true)
        ..failRestore = true;
      await repository.saveProgress(
        bookId: 'book',
        locator: epubLocator(),
        percent: 0.2,
      );
      repository.saveCalls = 0;
      final controller = ReaderProgressController(
        bookId: 'book',
        repository: repository,
        document: epubDoc,
        timerScheduler: scheduler.schedule,
        clock: clock.call,
      );
      await controller.load();
      controller.start();
      await pumpEventQueue();
      expect(controller.isRestoring, isFalse);
      expect(epubDoc.restoreCalls, hasLength(1));
      expect(repository.saveCalls, 0);

      final start = epubLocator(cfi: 'epubcfi(/6/2!/4/2)');
      epubDoc.emitPosition(locator: start, percent: 0.05);
      await pumpEventQueue();
      scheduler.fireLatest();
      await controller.flush();
      expect((await repository.getProgress('book'))!.locator, start);
      await controller.dispose();
      epubDoc.dispose();
    },
  );

  test('PDF and EPUB saved rows are ignored by the other format', () async {
    final pdfDoc = FakeReaderDocumentController(pageCount: 12);
    await repository.saveProgress(
      bookId: 'book',
      locator: epubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3),
      percent: 0.5,
    );
    final pdfController = ReaderProgressController(
      bookId: 'book',
      repository: repository,
      document: pdfDoc,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
    );
    await pdfController.load();
    expect(pdfController.initialPage, 1);
    pdfController.start();
    await pumpEventQueue();
    expect(pdfDoc.restoreCalls, isEmpty);
    await pdfController.dispose();

    final epubDoc = FakeEpubDocumentController(isReady: true);
    await repository.saveProgress(
      bookId: 'book',
      locator: locator(5),
      percent: 5 / 12,
    );
    final epubController = ReaderProgressController(
      bookId: 'book',
      repository: repository,
      document: epubDoc,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
    );
    await epubController.load();
    epubController.start();
    await pumpEventQueue();
    expect(epubDoc.restoreCalls, isEmpty);
    expect(epubDoc.position!.locator, isA<EpubLocator>());
    await epubController.dispose();
    epubDoc.dispose();
    pdfDoc.dispose();
  });

  test('EPUB progress flushes on commit, lifecycle and dispose', () async {
    final epubDoc = FakeEpubDocumentController(isReady: true);
    final controller = ReaderProgressController(
      bookId: 'book',
      repository: repository,
      document: epubDoc,
      timerScheduler: scheduler.schedule,
      clock: clock.call,
    );
    await controller.load();
    controller.start();
    final first = epubLocator(cfi: 'epubcfi(/6/4!/4/2)', chapterIndex: 1);
    epubDoc.emitPosition(locator: first, percent: 0.3);
    await pumpEventQueue();
    epubDoc.emitCommit();
    await pumpEventQueue();
    var progress = await repository.getProgress('book');
    expect(progress!.locator, first);

    final second = epubLocator(cfi: 'epubcfi(/6/6!/4/2)', chapterIndex: 2);
    epubDoc.emitPosition(locator: second, percent: 0.5);
    await pumpEventQueue();
    controller.handleAppLifecycleState(AppLifecycleState.paused);
    await pumpEventQueue();
    progress = await repository.getProgress('book');
    expect(progress!.locator, second);

    final third = epubLocator(cfi: 'epubcfi(/6/8!/4/2)', chapterIndex: 3);
    epubDoc.emitPosition(locator: third, percent: 0.7);
    await pumpEventQueue();
    await controller.dispose();
    progress = await repository.getProgress('book');
    expect(progress!.locator, third);
    epubDoc.dispose();
  });
}

class RecordingReaderRepository extends ReaderRepository {
  RecordingReaderRepository(super.db, {super.clock});

  int saveCalls = 0;
  int failuresRemaining = 0;

  @override
  Future<void> saveProgress({
    required String bookId,
    required ReadingLocator locator,
    required double percent,
  }) async {
    saveCalls++;
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw StateError('save failed');
    }
    return super.saveProgress(
      bookId: bookId,
      locator: locator,
      percent: percent,
    );
  }
}

class FakeTimerScheduler {
  final List<FakeScheduledTimer> timers = [];

  void Function() schedule(Duration delay, void Function() callback) {
    final timer = FakeScheduledTimer(delay, callback);
    timers.add(timer);
    return timer.cancel;
  }

  int get activeCount => timers.where((timer) => timer.active).length;

  FakeScheduledTimer get latestActive =>
      timers.lastWhere((timer) => timer.active);

  void fireLatest() {
    latestActive.fire();
  }
}

class FakeScheduledTimer {
  FakeScheduledTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool active = true;

  void cancel() {
    active = false;
  }

  void fire() {
    if (!active) return;
    active = false;
    callback();
  }
}
