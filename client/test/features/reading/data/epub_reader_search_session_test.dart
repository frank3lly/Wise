import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
import 'package:wise/features/reading/data/epub_reader_search_session.dart';

import '../../../helpers/fake_epub_bridge.dart';

EpubSearchResult result(
  String cfi, {
  String excerpt = 'text',
  int? sectionIndex = 1,
  String? chapterLabel,
  int? page,
}) {
  return EpubSearchResult(
    cfi: cfi,
    excerpt: excerpt,
    sectionIndex: sectionIndex,
    chapterLabel: chapterLabel,
    page: page,
  );
}

void main() {
  late FakeEpubEngineBridge bridge;
  late EpubReaderSearchSession session;

  setUp(() {
    bridge = FakeEpubEngineBridge();
    session = EpubReaderSearchSession(bridge: bridge);
  });

  tearDown(() {
    session.dispose();
    if (!bridge.disposed) bridge.dispose();
  });

  test(
    'starts a search, tracks progress, batches results and completes',
    () async {
      session.start('lantern');
      expect(session.query, 'lantern');
      expect(session.isSearching, isTrue);
      expect(session.matchCount, 0);
      expect(session.currentIndex, isNull);
      expect(session.searchingPageNumber, isNull);
      expect(session.totalPageCount, isNull);
      expect(bridge.searchCalls, ['lantern']);

      bridge.emitEvent(
        const EpubEngineSearchProgress(
          query: 'lantern',
          progress: 0.4,
          sectionIndex: 1,
          hasText: true,
        ),
      );
      await pumpEventQueue();
      expect(session.progress, 0.4);

      bridge.emitEvent(
        EpubEngineSearchResults(
          query: 'lantern',
          results: [
            result(
              'epubcfi(/6/8!/4/2)',
              excerpt: 'first',
              chapterLabel: 'Chapter III',
              page: 12,
            ),
            result('epubcfi(/6/8!/4/4)', excerpt: 'second'),
          ],
          total: 2,
        ),
      );
      await pumpEventQueue();
      expect(session.matchCount, 2);
      expect(session.currentIndex, 0);
      expect(bridge.goToSearchResultCalls, isEmpty);
      expect(session.occurrences, hasLength(2));
      expect(session.occurrences.first.chapterLabel, 'Chapter III');
      expect(session.occurrences.first.pageNumber, 12);
      expect(session.occurrences.first.excerpt, 'first');
      expect(session.occurrences.last.pageNumber, isNull);

      bridge.emitEvent(
        EpubEngineSearchResults(
          query: 'lantern',
          results: [result('epubcfi(/6/10!/4/2)')],
          total: 3,
        ),
      );
      await pumpEventQueue();
      expect(session.matchCount, 3);
      expect(session.currentIndex, 0);
      expect(bridge.goToSearchResultCalls, isEmpty);

      await session.goToMatch();
      expect(bridge.goToSearchResultCalls, ['epubcfi(/6/8!/4/2)']);

      bridge.emitEvent(
        const EpubEngineSearchComplete(
          query: 'lantern',
          total: 3,
          textlessSections: 0,
        ),
      );
      await pumpEventQueue();
      expect(session.isSearching, isFalse);
      expect(session.isComplete, isTrue);
      expect(session.progress, 1);
      expect(session.hasPartialText, isFalse);
      expect(session.hasUnavailableText, isFalse);
      expect(session.error, isNull);
    },
  );

  test('next and previous move through results and wrap around', () async {
    session.start('lantern');
    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'lantern',
        results: [
          result('epubcfi(/6/8!/4/2)'),
          result('epubcfi(/6/8!/4/4)'),
          result('epubcfi(/6/8!/4/6)'),
        ],
        total: 3,
      ),
    );
    await pumpEventQueue();
    expect(session.currentIndex, 0);

    await session.goToNext();
    expect(session.currentIndex, 1);
    await session.goToNext();
    expect(session.currentIndex, 2);
    await session.goToNext();
    expect(session.currentIndex, 0);
    session.selectMatch(2);
    expect(session.currentIndex, 2);
    await session.goToPrevious();
    expect(session.currentIndex, 1);
    expect(bridge.goToSearchResultCalls, isEmpty);

    await session.goToMatch();
    expect(bridge.goToSearchResultCalls, ['epubcfi(/6/8!/4/4)']);
  });

  test('reports partial and unavailable text without crashing', () async {
    session.start('lantern');
    bridge.emitEvent(
      const EpubEngineSearchProgress(
        query: 'lantern',
        progress: 0.5,
        sectionIndex: 0,
        hasText: false,
      ),
    );
    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'lantern',
        results: [result('epubcfi(/6/8!/4/2)')],
        total: 1,
      ),
    );
    bridge.emitEvent(
      const EpubEngineSearchComplete(
        query: 'lantern',
        total: 1,
        textlessSections: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.hasPartialText, isTrue);
    expect(session.hasUnavailableText, isFalse);

    session.start('missing');
    bridge.emitEvent(
      const EpubEngineSearchProgress(
        query: 'missing',
        progress: 0.5,
        hasText: false,
      ),
    );
    bridge.emitEvent(
      const EpubEngineSearchComplete(
        query: 'missing',
        total: 0,
        textlessSections: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.matchCount, 0);
    expect(session.hasUnavailableText, isTrue);
    expect(session.hasPartialText, isFalse);
    expect(session.error, isNull);
  });

  test('reports search errors and clear resets the session', () async {
    session.start('lantern');
    bridge.emitEvent(
      const EpubEngineError(command: 'search', message: 'search failed'),
    );
    await pumpEventQueue();
    expect(session.error, 'search failed');
    expect(session.isSearching, isFalse);

    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'lantern',
        results: [result('epubcfi(/6/8!/4/2)')],
        total: 1,
      ),
    );
    await pumpEventQueue();
    session.clear();
    await pumpEventQueue();
    expect(session.query, '');
    expect(session.matchCount, 0);
    expect(session.currentIndex, isNull);
    expect(session.isSearching, isFalse);
    expect(session.isComplete, isFalse);
    expect(session.error, isNull);
    expect(bridge.clearSearchCalls, 1);

    session.clear();
    expect(bridge.clearSearchCalls, 2);
  });

  test('replaces a previous query and ignores old query events', () async {
    session.start('first');
    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'first',
        results: [result('epubcfi(/6/8!/4/2)')],
        total: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.matchCount, 1);

    session.start('second');
    expect(session.query, 'second');
    expect(session.matchCount, 0);
    expect(session.currentIndex, isNull);
    expect(bridge.searchCalls, ['first', 'second']);

    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'first',
        results: [result('epubcfi(/6/8!/4/4)')],
        total: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.matchCount, 0);

    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'second',
        results: [result('epubcfi(/6/10!/4/2)')],
        total: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.matchCount, 1);
    expect(session.currentIndex, 0);
    expect(bridge.goToSearchResultCalls, isEmpty);

    await session.goToMatch();
    expect(bridge.goToSearchResultCalls, ['epubcfi(/6/10!/4/2)']);
  });

  test('dispose clears the engine search and releases the listener', () async {
    session.start('lantern');
    await pumpEventQueue();
    session.dispose();
    await pumpEventQueue();
    expect(bridge.clearSearchCalls, 1);

    bridge.emitEvent(
      EpubEngineSearchResults(
        query: 'lantern',
        results: [result('epubcfi(/6/8!/4/2)')],
        total: 1,
      ),
    );
    await pumpEventQueue();
    expect(session.matchCount, 0);
  });
}
