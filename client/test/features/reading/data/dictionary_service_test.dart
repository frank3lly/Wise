import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/dictionary_service.dart';

void main() {
  group('extractDictionaryTerm', () {
    test('strips punctuation and quotes around words', () {
      expect(extractDictionaryTerm('  «palabra»,  '), 'palabra');
      expect(extractDictionaryTerm('“bonjour!”'), 'bonjour');
      expect(extractDictionaryTerm("l'école."), "l'école");
      expect(extractDictionaryTerm('word — another'), 'word');
    });

    test('returns an empty string for punctuation-only selections', () {
      expect(extractDictionaryTerm('  ...  '), '');
      expect(extractDictionaryTerm(''), '');
    });
  });

  group('extractDictionaryTerms', () {
    test('extracts up to four words in order and ignores duplicates', () {
      expect(extractDictionaryTerms('home of the free land'), [
        'home',
        'of',
        'the',
        'free',
      ]);
      expect(extractDictionaryTerms('home of the free'), [
        'home',
        'of',
        'the',
        'free',
      ]);
      expect(extractDictionaryTerms('one two'), ['one', 'two']);
      expect(extractDictionaryTerms('home home HOME of'), ['home', 'of']);
      expect(extractDictionaryTerms('  ...  '), isEmpty);
    });
  });

  group('normalizeDictionaryLanguage', () {
    test('maps language tags and names to dictionary codes', () {
      expect(normalizeDictionaryLanguage('es'), 'es');
      expect(normalizeDictionaryLanguage('es-MX'), 'es');
      expect(normalizeDictionaryLanguage('Spanish'), 'es');
      expect(normalizeDictionaryLanguage('fr-FR'), 'fr');
      expect(normalizeDictionaryLanguage('français'), 'fr');
      expect(normalizeDictionaryLanguage('en-US'), 'en');
      expect(normalizeDictionaryLanguage('eng'), 'en');
      expect(normalizeDictionaryLanguage('spa'), 'es');
      expect(normalizeDictionaryLanguage('de'), 'de');
      expect(normalizeDictionaryLanguage(''), isNull);
      expect(normalizeDictionaryLanguage(null), isNull);
    });
  });

  group('parseWiktionaryDefinition', () {
    Map<String, dynamic> sampleData() {
      return <String, dynamic>{
        'en': [
          {
            'partOfSpeech': 'Noun',
            'language': 'English',
            'definitions': [
              {
                'definition': '<span class="Latn"><a href="/wiki/house">house</a></span>; residence',
              },
            ],
          },
        ],
        'es': [
          {
            'partOfSpeech': 'Interjection',
            'language': 'Spanish',
            'definitions': [
              {'definition': '<a href="/wiki/hello">hello</a>, hi'},
              {
                'definition': 'A greeting.<ol><li>first <i>use</i></li><li>second &amp; more</li></ol>',
              },
            ],
          },
          {
            'partOfSpeech': 'Noun',
            'language': 'Spanish',
            'definitions': [
              {'definition': 'A pause or <b>break</b>.'},
            ],
          },
        ],
        'fr': [
          {
            'partOfSpeech': 'Interjection',
            'language': 'French',
            'definitions': [
              {'definition': 'good day; <a href="/wiki/hello">hello</a>'},
            ],
          },
        ],
      };
    }

    test('selects the hinted language and keeps grouped parts of speech', () {
      final result = parseWiktionaryDefinition(
        sampleData(),
        term: 'hola',
        languageHint: 'es-ES',
      );
      expect(result.status, DictionaryLookupStatus.found);
      expect(result.term, 'hola');
      expect(result.languageName, 'Spanish');
      expect(result.entries, hasLength(2));
      expect(result.entries.first.partOfSpeech, 'Interjection');
      expect(result.entries.first.definitions.first, 'hello, hi');
      expect(
        result.entries.first.definitions[1],
        'A greeting. • first use • second & more',
      );
      expect(result.entries.last.partOfSpeech, 'Noun');
      expect(result.entries.last.definitions, ['A pause or break.']);
    });

    test('selects French and falls back to English then first language', () {
      final french = parseWiktionaryDefinition(
        sampleData(),
        term: 'bonjour',
        languageHint: 'fr',
      );
      expect(french.languageName, 'French');
      expect(french.entries.single.definitions, ['good day; hello']);

      final fallback = parseWiktionaryDefinition(
        sampleData(),
        term: 'casa',
        languageHint: 'de',
      );
      expect(fallback.languageName, 'English');
      expect(fallback.entries.single.definitions.first, 'house; residence');

      final first = parseWiktionaryDefinition(<String, dynamic>{
        'it': sampleData()['fr'],
      }, term: 'ciao');
      expect(first.languageName, 'Italian');
    });

    test('returns notFound when no definitions are available', () {
      final result = parseWiktionaryDefinition(
        <String, dynamic>{},
        term: 'missing',
        languageHint: 'en',
      );
      expect(result.status, DictionaryLookupStatus.notFound);
    });
  });

  group('WiktionaryDictionaryService', () {
    test('looks up an encoded word and returns found definitions', () async {
      Uri? requested;
      final service = WiktionaryDictionaryService(
        fetch: (uri) async {
          requested = uri;
          return DictionaryHttpResponse(
            statusCode: 200,
            body: '{"en":[{"partOfSpeech":"Noun","definitions":[{"definition":"A greeting."}]}]}',
          );
        },
      );

      final result = await service.lookup(
        '  «Hello!»  ',
        languageHint: 'en-US',
      );
      expect(requested?.host, 'en.wiktionary.org');
      expect(requested?.path, '/api/rest_v1/page/definition/Hello');
      expect(result.status, DictionaryLookupStatus.found);
      expect(result.languageName, 'English');
      expect(result.entries.single.definitions, ['A greeting.']);
    });

    test('returns notFound for an HTTP 404', () async {
      final service = WiktionaryDictionaryService(
        fetch: (uri) async =>
            const DictionaryHttpResponse(statusCode: 404, body: '{}'),
      );
      final result = await service.lookup('nonsenseword');
      expect(result.status, DictionaryLookupStatus.notFound);
    });

    test('returns offline for network failures and timeouts', () async {
      final socketService = WiktionaryDictionaryService(
        fetch: (uri) async => throw const SocketException('offline'),
      );
      expect(
        (await socketService.lookup('word')).status,
        DictionaryLookupStatus.offline,
      );

      final timeoutService = WiktionaryDictionaryService(
        fetch: (uri) async => throw TimeoutException('slow'),
      );
      expect(
        (await timeoutService.lookup('word')).status,
        DictionaryLookupStatus.offline,
      );
    });

    test('returns error for server or malformed responses', () async {
      final serverError = WiktionaryDictionaryService(
        fetch: (uri) async =>
            const DictionaryHttpResponse(statusCode: 503, body: ''),
      );
      expect(
        (await serverError.lookup('word')).status,
        DictionaryLookupStatus.error,
      );

      final malformed = WiktionaryDictionaryService(
        fetch: (uri) async =>
            const DictionaryHttpResponse(statusCode: 200, body: '[]'),
      );
      expect(
        (await malformed.lookup('word')).status,
        DictionaryLookupStatus.error,
      );
    });

    test('encodes accented words once in the request path', () async {
      Uri? requested;
      final service = WiktionaryDictionaryService(
        fetch: (uri) async {
          requested = uri;
          return const DictionaryHttpResponse(
            statusCode: 200,
            body: '{"es":[{"partOfSpeech":"Verb","definitions":[{"definition":"Ocurrió."}]}]}',
          );
        },
      );
      final result = await service.lookup('sucedió', languageHint: 'es');
      expect(requested?.toString(), contains('sucedi%C3%B3'));
      expect(requested?.toString(), isNot(contains('%25')));
      expect(result.status, DictionaryLookupStatus.found);
      expect(result.languageName, 'Spanish');
    });

    test('looks up up to four words and returns one result per word', () async {
      final requested = <String>[];
      final service = WiktionaryDictionaryService(
        fetch: (uri) async {
          final word = uri.pathSegments.last;
          requested.add(word);
          return DictionaryHttpResponse(
            statusCode: 200,
            body:
                '{"en":[{"partOfSpeech":"Word","definitions":[{"definition":"Meaning of $word."}]}]}',
          );
        },
      );

      final results = await service.lookupSelection(
        'home of the free land',
        languageHint: 'en',
      );
      expect(requested, ['home', 'of', 'the', 'free']);
      expect(results.map((result) => result.term), [
        'home',
        'of',
        'the',
        'free',
      ]);
      expect(results.last.entries.single.definitions, ['Meaning of free.']);
    });

    test('retries a lowercase form after a 404', () async {
      final requested = <String>[];
      final service = WiktionaryDictionaryService(
        fetch: (uri) async {
          requested.add(uri.pathSegments.last);
          if (requested.length == 1) {
            return const DictionaryHttpResponse(statusCode: 404, body: '{}');
          }
          return const DictionaryHttpResponse(
            statusCode: 200,
            body: '{"en":[{"partOfSpeech":"Noun","definitions":[{"definition":"A thing."}]}]}',
          );
        },
      );
      final result = await service.lookup('Word');
      expect(requested, ['Word', 'word']);
      expect(result.status, DictionaryLookupStatus.found);
    });
  });
}
