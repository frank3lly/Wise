import 'package:wise/features/reading/data/dictionary_service.dart';

/// Configurable in-memory dictionary service for widget tests.
class FakeDictionaryService implements DictionaryService {
  FakeDictionaryService({
    this.result = const DictionaryLookupResult(
      term: 'word',
      status: DictionaryLookupStatus.notFound,
    ),
    this.handler,
    this.selectionHandler,
  });

  DictionaryLookupResult result;
  Future<DictionaryLookupResult> Function(
    String selectionText,
    String? languageHint,
  )?
  handler;
  Future<List<DictionaryLookupResult>> Function(
    String selectionText,
    String? languageHint,
  )?
  selectionHandler;

  final List<(String, String?)> calls = [];
  final List<(String, String?)> selectionCalls = [];
  final Map<String, DictionaryLookupResult> resultsByTerm = {};

  @override
  Future<DictionaryLookupResult> lookup(
    String selectionText, {
    String? languageHint,
  }) async {
    calls.add((selectionText, languageHint));
    final custom = handler;
    if (custom != null) return custom(selectionText, languageHint);
    final term = extractDictionaryTerm(selectionText).toLowerCase();
    return resultsByTerm[term] ?? result;
  }

  @override
  Future<List<DictionaryLookupResult>> lookupSelection(
    String selectionText, {
    String? languageHint,
  }) async {
    selectionCalls.add((selectionText, languageHint));
    final custom = selectionHandler;
    if (custom != null) return custom(selectionText, languageHint);
    final terms = extractDictionaryTerms(selectionText);
    if (terms.isEmpty) {
      return [await lookup(selectionText, languageHint: languageHint)];
    }
    return [
      for (final term in terms) await lookup(term, languageHint: languageHint),
    ];
  }
}
