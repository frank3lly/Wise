import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/translation_service.dart';

void main() {
  group('translation language helpers', () {
    test('normalizes hints and chooses sensible defaults', () {
      expect(normalizeTranslationLanguage('es-ES'), 'es');
      expect(normalizeTranslationLanguage('Spanish'), 'es');
      expect(normalizeTranslationLanguage('xx'), isNull);
      expect(defaultTranslationSourceLanguage('fr'), 'fr');
      expect(defaultTranslationSourceLanguage(null), 'en');
      expect(defaultTranslationTargetLanguage('en'), 'es');
      expect(defaultTranslationTargetLanguage('es'), 'en');
    });

    test('decodes HTML entities from translated text', () {
      expect(
        decodeTranslationText('Tom &amp; Jerry &#39;hi&#39;'),
        "Tom & Jerry 'hi'",
      );
    });
  });

  group('MyMemoryTranslationService', () {
    test(
      'translates text through MyMemory with an encoded language pair',
      () async {
        Uri? requested;
        final service = MyMemoryTranslationService(
          fetch: (uri) async {
            requested = uri;
            return const TranslationHttpResponse(
              statusCode: 200,
              body: '{"responseData":{"translatedText":"Hola mundo"},"responseStatus":200,"quotaFinished":false}',
            );
          },
        );

        final result = await service.translate(
          text: '  Hello world  ',
          sourceLanguage: 'en',
          targetLanguage: 'es',
        );
        expect(requested?.host, 'api.mymemory.translated.net');
        expect(requested?.path, '/get');
        expect(requested?.queryParameters['q'], 'Hello world');
        expect(requested?.queryParameters['langpair'], 'en|es');
        expect(result.status, TranslationStatus.success);
        expect(result.translatedText, 'Hola mundo');
        expect(result.sourceLanguage, 'en');
        expect(result.targetLanguage, 'es');
      },
    );

    test('handles offline, timeout and HTTP failures', () async {
      final socketService = MyMemoryTranslationService(
        fetch: (uri) async => throw const SocketException('offline'),
      );
      expect(
        (await socketService.translate(
          text: 'hello',
          sourceLanguage: 'en',
          targetLanguage: 'es',
        )).status,
        TranslationStatus.offline,
      );

      final timeoutService = MyMemoryTranslationService(
        fetch: (uri) async => throw TimeoutException('slow'),
      );
      expect(
        (await timeoutService.translate(
          text: 'hello',
          sourceLanguage: 'en',
          targetLanguage: 'es',
        )).status,
        TranslationStatus.offline,
      );

      final serverError = MyMemoryTranslationService(
        fetch: (uri) async =>
            const TranslationHttpResponse(statusCode: 503, body: ''),
      );
      expect(
        (await serverError.translate(
          text: 'hello',
          sourceLanguage: 'en',
          targetLanguage: 'es',
        )).status,
        TranslationStatus.error,
      );
    });

    test('treats malformed, quota and warning responses as errors', () async {
      for (final body in <String>[
        '[]',
        '{"responseData":"bad"}',
        '{"responseData":{"translatedText":""},"responseStatus":200}',
        '{"responseData":{"translatedText":"hi"},"responseStatus":429}',
        '{"responseData":{"translatedText":"hi"},"quotaFinished":true,"responseStatus":200}',
        '{"responseData":{"translatedText":"MYMEMORY WARNING: quota"},"responseStatus":200}',
      ]) {
        final service = MyMemoryTranslationService(
          fetch: (uri) async =>
              TranslationHttpResponse(statusCode: 200, body: body),
        );
        final result = await service.translate(
          text: 'hello',
          sourceLanguage: 'en',
          targetLanguage: 'es',
        );
        expect(result.status, TranslationStatus.error, reason: body);
      }
    });
  });
}
