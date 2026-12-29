import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
import 'package:wise/features/reading/domain/highlight.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';

void main() {
  group('EpubBridgeProtocol', () {
    test('bridge CSS forces theme text color and vivid highlights', () {
      final source = File('assets/epub_reader/bridge.js').readAsStringSync();
      expect(source, contains('body, body * {'));
      expect(source, contains("yellow: '#FFD400'"));
      expect(source, contains("green: '#00C853'"));
      expect(source, contains("blue: '#1E90FF'"));
      expect(source, contains("pink: '#FF2D8A'"));
      expect(source, contains("red: '#FF1744'"));
      expect(source, contains('--overlayer-highlight-opacity:'));
      expect(source, contains('--overlayer-highlight-blend-mode:'));
      expect(source, contains("night: '1'"));
      expect(source, contains("light: '1'"));
      expect(source, contains("sepia: '1'"));
    });

    test(
      'Android selection scrolls text while Windows selection turns pages',
      () {
        final bridge = File('assets/epub_reader/bridge.js').readAsStringSync();
        final paginator = File('assets/epub_reader/vendor/foliate/paginator.js')
            .readAsStringSync();

        expect(bridge, contains('ensureSelectionScrollFlow'));
        expect(bridge, contains('startSelectionAutoScroll'));
        expect(bridge, contains('scrollSelectionStep'));
        expect(bridge, contains('scrollForSelection'));
        expect(bridge, contains('scrollSelectionPage'));

        final customAdjust = bridge.substring(
          bridge.indexOf('async function adjustCustomSelection'),
          bridge.indexOf('function maintainEdgePush'),
        );
        expect(customAdjust, contains('ensureSelectionScrollFlow'));
        expect(customAdjust, contains('startSelectionAutoScroll'));

        final desktopMove = bridge.substring(
          bridge.indexOf('async function handleDesktopSelectionMove'),
          bridge.indexOf('function attachDesktopSelectionHandlers'),
        );
        expect(desktopMove, isNot(contains('ensureSelectionScrollFlow')));
        expect(desktopMove, isNot(contains('scrollSelectionStep')));
        expect(desktopMove, contains('scrollSelectionPage'));
        expect(desktopMove, contains('maintainEdgePush'));
        expect(desktopMove, contains('drag.edgeLatch'));
        expect(bridge, contains('if (!atEdge) state.edgeLatch = null'));

        expect(paginator, contains('setSelectionScrollMode'));
        expect(paginator, contains('get selectionScrolling()'));
        final scrollForSelection = paginator.substring(
          paginator.indexOf('async scrollForSelection'),
          paginator.indexOf(
            'async goTo',
            paginator.indexOf('async scrollForSelection'),
          ),
        );
        expect(scrollForSelection, contains('if (this.#selectionScrolling)'));
        expect(scrollForSelection, contains('element.scrollTop = next'));
        expect(
          scrollForSelection,
          contains("await this.#scrollToPage(targetPage, 'page', false)"),
        );
      },
    );

    test('bridge keeps the first EPUB page estimate across restores', () {
      final bridge = File('assets/epub_reader/bridge.js').readAsStringSync();
      final webviewBridge = File(
        'lib/features/reading/data/webview_epub_engine_bridge.dart',
      ).readAsStringSync();
      expect(webviewBridge, contains("'pageCount': _lastOpenPageCount"));
      expect(bridge, contains('requestedPageCount'));
      expect(bridge, contains('&& estimatedBookPageCount == null'));
      final applyStyle = bridge.substring(
        bridge.indexOf('async function applyStyle'),
        bridge.indexOf('function resolveSearchPageEstimate'),
      );
      expect(applyStyle, isNot(contains('estimatedBookPageCount = null')));
      final resize = bridge.substring(
        bridge.indexOf("window.addEventListener('resize'"),
        bridge.indexOf("window.addEventListener('beforeunload'"),
      );
      expect(resize, isNot(contains('estimatedBookPageCount = null')));
    });

    test('encodes command scripts with a JSON string payload', () {
      final script = EpubBridgeProtocol.commandScript({
        'type': 'goTo',
        'target': 'epubcfi(/6/2!/4/2)',
      });
      expect(script, contains('window.wiseEpubBridge?.receive('));
      expect(script, contains('epubcfi(/6/2!/4/2)'));
    });

    test('decodes ready events with metadata and nested TOC', () {
      final payload = jsonEncode({
        'type': 'ready',
        'metadata': {
          'title': 'The Quiet Slope',
          'author': 'Ada Lovelace',
          'language': 'en',
        },
        'toc': [
          {
            'label': 'Part One',
            'href': 'text/chapter1.xhtml',
            'children': [
              {'label': 'Chapter 1', 'href': 'text/chapter1.xhtml'},
            ],
          },
        ],
      });
      final event = EpubBridgeProtocol.tryDecodeEvent(payload);
      expect(event, isA<EpubEngineReady>());
      final ready = event as EpubEngineReady;
      expect(ready.metadata.title, 'The Quiet Slope');
      expect(ready.metadata.author, 'Ada Lovelace');
      expect(ready.toc.single.children.single.href, 'text/chapter1.xhtml');
    });

    test('decodes relocated, error and closed events', () {
      final relocated = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'relocated',
        'cfi': 'epubcfi(/6/2!/4/2)',
        'sectionIndex': 2,
        'fraction': 1.5,
        'tocLabel': 'Chapter 3',
      }) as EpubEngineRelocated;
      expect(relocated.sectionIndex, 2);
      expect(relocated.fraction, 1.0);
      expect(relocated.tocLabel, 'Chapter 3');
      expect(relocated.page, isNull);
      expect(relocated.pageCount, isNull);

      final paginated = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'relocated',
        'cfi': 'epubcfi(/6/2!/4/2)',
        'sectionIndex': 2,
        'fraction': 0.25,
        'page': 12,
        'pageCount': 240,
      }) as EpubEngineRelocated;
      expect(paginated.page, 12);
      expect(paginated.pageCount, 240);

      final error = EpubBridgeProtocol.tryDecodeEvent(
        jsonEncode({'type': 'error', 'command': 'goTo', 'message': 'Bad CFI'}),
      ) as EpubEngineError;
      expect(error.command, 'goTo');
      expect(error.message, 'Bad CFI');

      final closed = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'closed',
        'reason': 'command',
      }) as EpubEngineClosed;
      expect(closed.reason, 'command');

      final topEdge = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'pointerEdge',
        'edge': 'top',
      }) as EpubEnginePointerEdge;
      expect(topEdge.edge, 'top');
      final bottomEdge = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'pointerEdge',
        'edge': 'bottom',
      }) as EpubEnginePointerEdge;
      expect(bottomEdge.edge, 'bottom');
      final noneEdge = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'pointerEdge',
        'edge': 'none',
      }) as EpubEnginePointerEdge;
      expect(noneEdge.edge, 'none');

      final chapterLabels = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'chapterLabels',
        'requestId': 4,
        'labels': {
          'epubcfi(/6/8!/4/2/1:0)': ' Chapter III ',
          'epubcfi(/6/8!/4/2/1:8)': null,
        },
      }) as EpubEngineChapterLabels;
      expect(chapterLabels.requestId, 4);
      expect(chapterLabels.labels, {'epubcfi(/6/8!/4/2/1:0)': 'Chapter III'});
    });

    test('recognises the internal pageReady handshake', () {
      expect(EpubBridgeProtocol.isPageReady({'type': 'pageReady'}), isTrue);
      expect(
        EpubBridgeProtocol.isPageReady(jsonEncode({'type': 'pageReady'})),
        isTrue,
      );
      expect(EpubBridgeProtocol.isPageReady('not json'), isFalse);
    });

    test('rejects malformed payloads without throwing', () {
      for (final payload in <Object?>[
        '',
        'not json',
        '[]',
        42,
        {'type': 'unknown'},
        {'type': 'ready'},
        {'type': 'ready', 'metadata': 'bad', 'toc': []},
        {'type': 'relocated', 'cfi': 12, 'sectionIndex': 0, 'fraction': 0},
        {'type': 'relocated', 'cfi': 'nope', 'sectionIndex': 0, 'fraction': 0},
        {
          'type': 'relocated',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'sectionIndex': -1,
          'fraction': 0,
        },
        {
          'type': 'relocated',
          'cfi': 'epubcfi(/6/2!/4/2)',
          'sectionIndex': 0,
          'fraction': 'half',
        },
        {'type': 'error'},
        {'type': 'error', 'message': ''},
        {'type': 'pointerEdge'},
        {'type': 'pointerEdge', 'edge': 'left'},
        {'type': 'chapterLabels', 'requestId': 1},
        {'type': 'chapterLabels', 'requestId': 1, 'labels': 'bad'},
      ]) {
        expect(
          EpubBridgeProtocol.tryDecodeEvent(payload),
          isNull,
          reason: '$payload',
        );
      }
    });
    test(
      'decodes selection, annotation tap and selection rejection events',
      () {
        final selection = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'selection',
          'text': 'Hello world',
          'cfi': 'epubcfi(/6/8!/4/2/1:0)',
          'cfiRange': 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
          'sectionIndex': 3,
        }) as EpubEngineSelection;
        expect(selection.text, 'Hello world');
        expect(selection.cfi, 'epubcfi(/6/8!/4/2/1:0)');
        expect(selection.cfiRange, 'epubcfi(/6/8!/4/2,/1:0,/1:11)');
        expect(selection.sectionIndex, 3);
        expect(selection.layout, isNull);

        final withLayout = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'selection',
          'text': 'Hello world',
          'cfi': 'epubcfi(/6/8!/4/2/1:0)',
          'cfiRange': 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
          'sectionIndex': 3,
          'layout': {
            'boxes': [
              {'left': 10.0, 'top': 20.0, 'width': 100.0, 'height': 30.0},
            ],
            'start': {'x': 10.0, 'y': 50.0},
            'end': {'x': 110.0, 'y': 50.0},
            'viewport': {'width': 400.0, 'height': 800.0},
            'customSelection': true,
          },
        }) as EpubEngineSelection;
        final layout = withLayout.layout!;
        expect(layout.boxes.single.left, 10.0);
        expect(layout.boxes.single.width, 100.0);
        expect(layout.start.x, 10.0);
        expect(layout.end.y, 50.0);
        expect(layout.viewportWidth, 400.0);
        expect(layout.viewportHeight, 800.0);
        expect(layout.customSelection, isTrue);

        final badLayout = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'selection',
          'text': 'Hello world',
          'cfi': 'epubcfi(/6/8!/4/2/1:0)',
          'cfiRange': 'epubcfi(/6/8!/4/2,/1:0,/1:11)',
          'sectionIndex': 3,
          'layout': {
            'boxes': [
              {'left': 10.0, 'top': 20.0, 'width': 0.0, 'height': 30.0},
            ],
            'start': {'x': 10.0, 'y': 50.0},
            'end': {'x': 110.0, 'y': 50.0},
            'viewport': {'width': 400.0, 'height': 800.0},
          },
        }) as EpubEngineSelection;
        expect(badLayout.layout, isNull);

        final empty = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'selection',
          'text': '',
          'cfi': null,
          'cfiRange': null,
          'sectionIndex': null,
        }) as EpubEngineSelection;
        expect(empty.text, isEmpty);
        expect(empty.cfi, isNull);
        expect(empty.cfiRange, isNull);
        expect(empty.sectionIndex, isNull);

        final rejected = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'selectionRejected',
          'message': 'Select text within one chapter to highlight it.',
        }) as EpubEngineSelectionRejected;
        expect(rejected.message, contains('one chapter'));

        final tap = EpubBridgeProtocol.tryDecodeEvent({
          'type': 'annotationTap',
          'id': 'h1',
          'cfiRange': 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
          'color': '#F2C94C',
          'sectionIndex': 1,
        }) as EpubEngineAnnotationTap;
        expect(tap.id, 'h1');
        expect(tap.cfiRange, 'epubcfi(/6/4!/4/2,/1:0,/1:5)');
        expect(tap.color, '#F2C94C');
        expect(tap.sectionIndex, 1);

        final annotation = const EpubHighlightAnnotation(
          id: 'h1',
          cfiRange: 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
          color: HighlightColor.green,
        );
        expect(annotation.toJson(), {
          'id': 'h1',
          'cfiRange': 'epubcfi(/6/4!/4/2,/1:0,/1:5)',
          'color': 'green',
        });

        for (final payload in <Map<String, dynamic>>[
          {'type': 'selection', 'text': 42},
          {'type': 'selection', 'text': 'Hi', 'cfi': 7},
          {'type': 'selectionRejected'},
          {'type': 'selectionRejected', 'message': '   '},
          {'type': 'annotationTap', 'cfiRange': 'not-a-range'},
          {'type': 'annotationTap', 'cfiRange': 4},
        ]) {
          expect(
            EpubBridgeProtocol.tryDecodeEvent(payload),
            isNull,
            reason: '$payload',
          );
        }
      },
    );

    test('builds style payloads for every theme and typography value', () {
      const expected = {
        ReaderTheme.night: {
          'name': 'night',
          'background': '#0A0A0A',
          'text': '#E8E4D8',
          'muted': '#8A8A8A',
          'line': '#262626',
          'link': '#8A8A8A',
        },
        ReaderTheme.light: {
          'name': 'light',
          'background': '#FFFFFF',
          'text': '#111111',
          'muted': '#6F6F6F',
          'line': '#D8D8D8',
          'link': '#6F6F6F',
        },
        ReaderTheme.sepia: {
          'name': 'sepia',
          'background': '#F3E9D6',
          'text': '#2A2118',
          'muted': '#7B6A54',
          'line': '#D8C7AA',
          'link': '#7B6A54',
        },
      };
      for (final entry in expected.entries) {
        final style = EpubReaderStyle.fromPreferences(
          ReaderPreferences(
            fontSize: 21,
            lineHeight: 1.7,
            margin: ReaderMargin.narrow,
            theme: entry.key,
          ),
        );
        final command = style.toCommand();
        expect(command['type'], 'style');
        expect(command['fontSize'], 21);
        expect(command['lineHeight'], 1.7);
        expect(command['margin'], 'narrow');
        expect(command['fontFamily'], 'Literata');
        expect(command['zen'], isFalse);
        expect(command['theme'], entry.value);
      }
      final zen = EpubReaderStyle.fromPreferences(
        ReaderPreferences.defaults,
        zen: true,
      );
      expect(zen.toCommand()['zen'], isTrue);
    });

    test('decodes search events and rejects malformed search payloads', () {
      final started = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'searchStarted',
        'query': 'lantern',
      });
      expect(started, isA<EpubEngineSearchStarted>());

      final progress = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'searchProgress',
        'query': 'lantern',
        'progress': 0.5,
        'sectionIndex': 2,
        'hasText': false,
      }) as EpubEngineSearchProgress;
      expect(progress.progress, 0.5);
      expect(progress.sectionIndex, 2);
      expect(progress.hasText, isFalse);

      final results = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'searchResults',
        'query': 'lantern',
        'results': [
          {
            'cfi': 'epubcfi(/6/8!/4/2)',
            'excerpt': '…lantern…',
            'sectionIndex': 3,
            'chapterLabel': ' Chapter III ',
            'page': 12,
          },
        ],
        'total': 1,
      }) as EpubEngineSearchResults;
      expect(results.results.single.cfi, 'epubcfi(/6/8!/4/2)');
      expect(results.results.single.sectionIndex, 3);
      expect(results.results.single.chapterLabel, 'Chapter III');
      expect(results.results.single.page, 12);

      final complete = EpubBridgeProtocol.tryDecodeEvent({
        'type': 'searchComplete',
        'query': 'lantern',
        'total': 6,
        'textlessSections': 1,
      }) as EpubEngineSearchComplete;
      expect(complete.total, 6);
      expect(complete.textlessSections, 1);

      expect(
        EpubBridgeProtocol.tryDecodeEvent({'type': 'searchStarted'}),
        isNull,
      );
      expect(
        EpubBridgeProtocol.tryDecodeEvent({
          'type': 'searchResults',
          'query': 'x',
          'results': [
            {'cfi': 'bad', 'excerpt': 'x'},
          ],
          'total': 1,
        }),
        isNull,
      );
      expect(
        EpubBridgeProtocol.tryDecodeEvent({
          'type': 'searchProgress',
          'query': 'x',
          'progress': double.nan,
        }),
        isNull,
      );
      expect(
        EpubBridgeProtocol.tryDecodeEvent({
          'type': 'searchComplete',
          'query': 'x',
          'total': -1,
        }),
        isNull,
      );
    });
  });
}
