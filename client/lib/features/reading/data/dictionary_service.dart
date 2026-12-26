import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Outcome of a dictionary lookup.
enum DictionaryLookupStatus { found, notFound, offline, error }

/// One part-of-speech group returned by the dictionary.
class DictionaryEntry {
  const DictionaryEntry({
    required this.partOfSpeech,
    required this.definitions,
  });

  final String partOfSpeech;
  final List<String> definitions;
}

/// A dictionary lookup result shown in the reader.
class DictionaryLookupResult {
  const DictionaryLookupResult({
    required this.term,
    required this.status,
    this.languageName,
    this.entries = const [],
  });

  final String term;
  final DictionaryLookupStatus status;
  final String? languageName;
  final List<DictionaryEntry> entries;

  bool get isFound =>
      status == DictionaryLookupStatus.found && entries.isNotEmpty;
}

/// A small HTTP response wrapper that keeps the lookup service testable.
class DictionaryHttpResponse {
  const DictionaryHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Fetches one dictionary definition response.
typedef DictionaryFetcher = Future<DictionaryHttpResponse> Function(Uri uri);

abstract interface class DictionaryService {
  Future<DictionaryLookupResult> lookup(
    String selectionText, {
    String? languageHint,
  });

  /// Looks up up to four words from [selectionText], in reading order.
  Future<List<DictionaryLookupResult>> lookupSelection(
    String selectionText, {
    String? languageHint,
  });
}

/// Looks up words through the free, keyless Wiktionary REST API.
///
/// The English Wiktionary contains entries for English, Spanish, French and
/// many other languages in the same JSON response, so one lightweight request
/// can serve books in multiple languages.
class WiktionaryDictionaryService implements DictionaryService {
  const WiktionaryDictionaryService({this.fetch});

  final DictionaryFetcher? fetch;

  static const Duration timeout = Duration(seconds: 8);

  @override
  Future<DictionaryLookupResult> lookup(
    String selectionText, {
    String? languageHint,
  }) {
    final term = extractDictionaryTerm(selectionText);
    if (term.isEmpty) {
      return Future.value(
        DictionaryLookupResult(
          term: selectionText.trim(),
          status: DictionaryLookupStatus.notFound,
        ),
      );
    }
    return _lookupTerm(term, normalizeDictionaryLanguage(languageHint));
  }

  @override
  Future<List<DictionaryLookupResult>> lookupSelection(
    String selectionText, {
    String? languageHint,
  }) {
    final terms = extractDictionaryTerms(selectionText);
    if (terms.isEmpty) {
      return Future.value([
        DictionaryLookupResult(
          term: selectionText.trim(),
          status: DictionaryLookupStatus.notFound,
        ),
      ]);
    }
    final hint = normalizeDictionaryLanguage(languageHint);
    return Future.wait([for (final term in terms) _lookupTerm(term, hint)]);
  }

  Future<DictionaryLookupResult> _lookupTerm(String term, String? hint) async {
    final attempts = <String>[term];
    final lower = term.toLowerCase();
    if (lower != term) attempts.add(lower);

    try {
      for (final attempt in attempts) {
        final response = await (fetch ?? _defaultFetch)(_definitionUri(attempt))
            .timeout(timeout);
        if (response.statusCode == HttpStatus.notFound) continue;
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return DictionaryLookupResult(
            term: term,
            status: DictionaryLookupStatus.error,
          );
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) {
          return DictionaryLookupResult(
            term: term,
            status: DictionaryLookupStatus.error,
          );
        }
        return parseWiktionaryDefinition(
          Map<String, dynamic>.from(decoded),
          term: term,
          languageHint: hint,
        );
      }
      return DictionaryLookupResult(
        term: term,
        status: DictionaryLookupStatus.notFound,
      );
    } on SocketException {
      return _offline(term);
    } on HandshakeException {
      return _offline(term);
    } on HttpException {
      return _offline(term);
    } on TimeoutException {
      return _offline(term);
    } catch (_) {
      return DictionaryLookupResult(
        term: term,
        status: DictionaryLookupStatus.error,
      );
    }
  }

  DictionaryLookupResult _offline(String term) {
    return DictionaryLookupResult(
      term: term,
      status: DictionaryLookupStatus.offline,
    );
  }

  Uri _definitionUri(String term) {
    final pathTerm = term.replaceAll(' ', '_');
    // Uri.https encodes the path exactly once. Passing an already encoded
    // component here would double-encode accented letters and fail with 400.
    return Uri.https(
      'en.wiktionary.org',
      '/api/rest_v1/page/definition/$pathTerm',
    );
  }

  Future<DictionaryHttpResponse> _defaultFetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'WiseReader/1.0 (dictionary lookup)',
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return DictionaryHttpResponse(
        statusCode: response.statusCode,
        body: body,
      );
    } finally {
      client.close(force: true);
    }
  }
}

final RegExp _dictionaryWordPattern = RegExp(
  r"[A-Za-z0-9\u00C0-\u024F\u0400-\u04FF\u0370-\u03FF]+"
  r"(?:['’\-][A-Za-z0-9\u00C0-\u024F\u0400-\u04FF\u0370-\u03FF]+)*",
  unicode: true,
);

/// Extracts up to [maxWords] words from a selection, in reading order.
List<String> extractDictionaryTerms(String selection, {int maxWords = 4}) {
  if (maxWords <= 0) return const [];
  final trimmed = selection.trim();
  if (trimmed.isEmpty) return const [];
  final terms = <String>[];
  final seen = <String>{};
  for (final match in _dictionaryWordPattern.allMatches(trimmed)) {
    final term = match.group(0);
    if (term == null || term.isEmpty) continue;
    if (seen.add(term.toLowerCase())) {
      terms.add(term);
    }
    if (terms.length >= maxWords) break;
  }
  return List.unmodifiable(terms);
}

/// Extracts the first lookup word from a text selection.
String extractDictionaryTerm(String selection) {
  final terms = extractDictionaryTerms(selection, maxWords: 1);
  return terms.isEmpty ? '' : terms.first;
}

/// Normalizes EPUB language metadata or a locale tag to a Wiktionary code.
String? normalizeDictionaryLanguage(String? raw) {
  if (raw == null) return null;
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  final named = <String, String>{
    'english': 'en',
    'spanish': 'es',
    'español': 'es',
    'espanol': 'es',
    'castellano': 'es',
    'french': 'fr',
    'français': 'fr',
    'francais': 'fr',
    'german': 'de',
    'deutsch': 'de',
    'italian': 'it',
    'italiano': 'it',
    'portuguese': 'pt',
    'português': 'pt',
    'dutch': 'nl',
    'polish': 'pl',
    'russian': 'ru',
  };
  for (final entry in named.entries) {
    if (value == entry.key || value.startsWith('${entry.key}-')) {
      return entry.value;
    }
  }
  final code = RegExp(r'^([a-z]{2,3})').firstMatch(value)?.group(1);
  if (code == null) return null;
  const aliases = <String, String>{
    'eng': 'en',
    'spa': 'es',
    'fre': 'fr',
    'fra': 'fr',
    'deu': 'de',
    'ger': 'de',
    'ita': 'it',
    'por': 'pt',
    'nld': 'nl',
    'dut': 'nl',
    'pol': 'pl',
    'rus': 'ru',
    'jpn': 'ja',
    'kor': 'ko',
    'zho': 'zh',
    'chi': 'zh',
  };
  final normalized = aliases[code] ?? code;
  return normalized.length == 2 || normalized.length == 3 ? normalized : null;
}

/// Parses the Wiktionary REST definition payload.
DictionaryLookupResult parseWiktionaryDefinition(
  Map<String, dynamic> data, {
  required String term,
  String? languageHint,
}) {
  final hint = normalizeDictionaryLanguage(languageHint);
  final candidates = <String>[
    ?hint,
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
  ];
  String? languageCode;
  for (final candidate in candidates) {
    final rawEntries = data[candidate];
    if (rawEntries is List && rawEntries.isNotEmpty) {
      languageCode = candidate;
      break;
    }
  }
  if (languageCode == null) {
    for (final entry in data.entries) {
      if (entry.key == 'other') continue;
      if (entry.value is List && (entry.value as List).isNotEmpty) {
        languageCode = entry.key;
        break;
      }
    }
  }
  if (languageCode == null) {
    return DictionaryLookupResult(
      term: term,
      status: DictionaryLookupStatus.notFound,
    );
  }
  final rawEntries = data[languageCode] as List;
  final groups = <String, List<String>>{};
  for (final rawEntry in rawEntries) {
    if (rawEntry is! Map) continue;
    final partOfSpeech = (rawEntry['partOfSpeech'] as String?)?.trim();
    final label = partOfSpeech == null || partOfSpeech.isEmpty
        ? 'Definition'
        : partOfSpeech;
    final rawDefinitions = rawEntry['definitions'];
    if (rawDefinitions is! List) continue;
    for (final rawDefinition in rawDefinitions) {
      if (rawDefinition is! Map) continue;
      final rawText = rawDefinition['definition'];
      if (rawText is! String) continue;
      final text = _cleanDefinition(rawText);
      if (text.isEmpty) continue;
      final bucket = groups.putIfAbsent(label, () => <String>[]);
      if (bucket.length >= 4) continue;
      if (!bucket.contains(text)) bucket.add(text);
    }
  }
  final entries = <DictionaryEntry>[
    for (final group in groups.entries)
      if (group.value.isNotEmpty)
        DictionaryEntry(
          partOfSpeech: group.key,
          definitions: List.unmodifiable(group.value),
        ),
  ].take(4).toList(growable: false);
  if (entries.isEmpty) {
    return DictionaryLookupResult(
      term: term,
      status: DictionaryLookupStatus.notFound,
    );
  }
  return DictionaryLookupResult(
    term: term,
    status: DictionaryLookupStatus.found,
    languageName: dictionaryLanguageName(languageCode),
    entries: List.unmodifiable(entries),
  );
}

const Map<String, String> _languageNames = <String, String>{
  'en': 'English',
  'es': 'Spanish',
  'fr': 'French',
  'de': 'German',
  'it': 'Italian',
  'pt': 'Portuguese',
  'nl': 'Dutch',
  'pl': 'Polish',
  'ru': 'Russian',
  'ja': 'Japanese',
  'ko': 'Korean',
  'zh': 'Chinese',
  'ar': 'Arabic',
  'tr': 'Turkish',
  'sv': 'Swedish',
  'uk': 'Ukrainian',
  'cs': 'Czech',
  'el': 'Greek',
  'he': 'Hebrew',
  'hi': 'Hindi',
  'id': 'Indonesian',
  'vi': 'Vietnamese',
};

String dictionaryLanguageName(String code) {
  return _languageNames[code.toLowerCase()] ?? code.toUpperCase();
}

String _cleanDefinition(String html) {
  var text = html
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(p|div|li|ol|ul|dd|dt)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'<[^>]*>'), '');
  text = _decodeEntities(text);
  final lines = text
      .split(RegExp(r'\n+'))
      .map(
        (line) => line
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceFirst(RegExp(r'^•\s*'), '')
            .trim(),
      )
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return '';
  return lines.join(' • ').trim();
}

String _decodeEntities(String input) {
  var text = input.replaceAllMapped(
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
