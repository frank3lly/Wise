import 'package:wise/features/reading/data/dictionary_service.dart';

/// Configurable in-memory dictionary service for widget tests.
class FakeDictionaryService implements DictionaryService {
  FakeDictionaryService({
    this.result = const DictionaryLookupResult(
      term: 'word',
      status: DictionaryLookupStatus.notFound,
    ),
    this.handler,
  });

  DictionaryLookupResult result;
  Future<DictionaryLookupResult> Function(
    String selectionText,
    String? languageHint,
  )?
  handler;

  final List<(String, String?)> calls = [];

  @override
  Future<DictionaryLookupResult> lookup(
    String selectionText, {
    String? languageHint,
  }) async {
    calls.add((selectionText, languageHint));
    final custom = handler;
    if (custom != null) return custom(selectionText, languageHint);
    return result;
  }
}
