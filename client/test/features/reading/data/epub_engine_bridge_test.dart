import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';
import 'package:wise/features/reading/domain/reader_preferences.dart';

void main() {
  group('EpubBridgeProtocol', () {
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
      ]) {
        expect(
          EpubBridgeProtocol.tryDecodeEvent(payload),
          isNull,
          reason: '$payload',
        );
      }
    });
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
        expect(command['theme'], entry.value);
      }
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
          },
        ],
        'total': 1,
      }) as EpubEngineSearchResults;
      expect(results.results.single.cfi, 'epubcfi(/6/8!/4/2)');
      expect(results.results.single.sectionIndex, 3);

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
