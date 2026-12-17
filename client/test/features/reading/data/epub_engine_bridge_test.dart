import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_engine_bridge.dart';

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
  });
}
