import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dictionary_service.dart';

/// Outcome of a translation request.
enum TranslationStatus { success, offline, error }

/// One supported translation language.
class TranslationLanguage {
  const TranslationLanguage(this.code, this.name);

  final String code;
  final String name;
}

/// Languages supported by the translation dialog and service.
final List<TranslationLanguage> translationLanguages = List.unmodifiable([
  for (final code in const [
    'en',
    'es',
    'fr',
    'de',
    'it',
    'pt',
    'nl',
    'pl',
    'ru',
    'ja',
    'ko',
    'zh',
    'ar',
    'tr',
    'sv',
    'uk',
    'cs',
    'el',
    'he',
    'hi',
    'id',
    'vi',
  ])
    TranslationLanguage(code, dictionaryLanguageName(code)),
]);

String translationLanguageName(String code) {
  final normalized = code.trim().toLowerCase();
  for (final language in translationLanguages) {
    if (language.code == normalized) return language.name;
  }
  return dictionaryLanguageName(normalized);
}

/// Normalizes a language tag or name to a supported translation code.
String? normalizeTranslationLanguage(String? raw) {
  final normalized = normalizeDictionaryLanguage(raw);
  if (normalized == null) return null;
  for (final language in translationLanguages) {
    if (language.code == normalized) return language.code;
  }
  return null;
}

String defaultTranslationSourceLanguage(String? languageHint) {
  return normalizeTranslationLanguage(languageHint) ?? 'en';
}

String defaultTranslationTargetLanguage(String sourceLanguage) {
  return sourceLanguage == 'en' ? 'es' : 'en';
}

/// One translation result shown in the reader.
class TranslationResult {
  const TranslationResult({
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.status,
  });

  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  final TranslationStatus status;

  bool get isSuccess =>
      status == TranslationStatus.success && translatedText.trim().isNotEmpty;
}

/// A small HTTP response wrapper that keeps the translation service testable.
class TranslationHttpResponse {
  const TranslationHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Fetches one translation response.
typedef TranslationFetcher = Future<TranslationHttpResponse> Function(Uri uri);

abstract interface class TranslationService {
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  });
}

/// Translates text through the free, keyless MyMemory API.
///
/// MyMemory provides a simple official HTTP endpoint for short passages with
/// no API key, which fits this local-first reader. Requests are short reader
/// selections, making it fast while still handling offline and quota errors.
class MyMemoryTranslationService implements TranslationService {
  const MyMemoryTranslationService({this.fetch});

  final TranslationFetcher? fetch;

  static const Duration timeout = Duration(seconds: 8);

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    final trimmed = text.trim();
    final source =
        normalizeTranslationLanguage(sourceLanguage) ?? sourceLanguage.trim();
    final target =
        normalizeTranslationLanguage(targetLanguage) ?? targetLanguage.trim();
    if (trimmed.isEmpty || source.isEmpty || target.isEmpty) {
      return TranslationResult(
        translatedText: '',
        sourceLanguage: source,
        targetLanguage: target,
        status: TranslationStatus.error,
      );
    }

    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': trimmed,
      'langpair': '$source|$target',
    });
    try {
      final response = await (fetch ?? _defaultFetch)(uri).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _error(source, target);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return _error(source, target);
      if (decoded['quotaFinished'] == true) return _error(source, target);
      final rawStatus = decoded['responseStatus'];
      final statusCode = rawStatus is num
          ? rawStatus.toInt()
          : int.tryParse('${rawStatus ?? ''}');
      if (statusCode != null && statusCode != 200) {
        return _error(source, target);
      }
      final responseData = decoded['responseData'];
      if (responseData is! Map) return _error(source, target);
      final rawText = responseData['translatedText'];
      if (rawText is! String) return _error(source, target);
      final translated = decodeTranslationText(rawText).trim();
      if (translated.isEmpty ||
          translated.toUpperCase().startsWith('MYMEMORY WARNING')) {
        return _error(source, target);
      }
      return TranslationResult(
        translatedText: translated,
        sourceLanguage: source,
        targetLanguage: target,
        status: TranslationStatus.success,
      );
    } on SocketException {
      return _offline(source, target);
    } on HandshakeException {
      return _offline(source, target);
    } on HttpException {
      return _offline(source, target);
    } on TimeoutException {
      return _offline(source, target);
    } catch (_) {
      return _error(source, target);
    }
  }

  TranslationResult _offline(String source, String target) {
    return TranslationResult(
      translatedText: '',
      sourceLanguage: source,
      targetLanguage: target,
      status: TranslationStatus.offline,
    );
  }

  TranslationResult _error(String source, String target) {
    return TranslationResult(
      translatedText: '',
      sourceLanguage: source,
      targetLanguage: target,
      status: TranslationStatus.error,
    );
  }

  Future<TranslationHttpResponse> _defaultFetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'WiseReader/1.0 (translation)',
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return TranslationHttpResponse(
        statusCode: response.statusCode,
        body: body,
      );
    } finally {
      client.close(force: true);
    }
  }
}

/// Decodes the HTML entities MyMemory may include in translated text.
String decodeTranslationText(String input) {
  var text = input;
  text = text.replaceAllMapped(
    RegExp(r'&#x([0-9a-fA-F]+);'),
    (match) => _codePoint(int.parse(match.group(1)!, radix: 16)),
  );
  text = text.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (match) => _codePoint(int.parse(match.group(1)!)),
  );
  const named = <String, String>{
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
  };
  return text.replaceAllMapped(RegExp(r'&([a-zA-Z]+);'), (match) {
    return named[match.group(1)!] ?? match.group(0)!;
  });
}

String _codePoint(int value) {
  try {
    return String.fromCharCodes([value]);
  } on RangeError {
    return '';
  }
}
