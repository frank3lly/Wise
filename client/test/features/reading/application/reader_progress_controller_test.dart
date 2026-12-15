import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/core/database/app_database.dart';
import 'package:wise/features/library/data/book_repository.dart';
import 'package:wise/features/library/domain/book_format.dart';
import 'package:wise/features/reading/application/reader_progress_controller.dart';
import 'package:wise/features/reading/data/reader_repository.dart';
import 'package:wise/features/reading/domain/reading_locator.dart';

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
