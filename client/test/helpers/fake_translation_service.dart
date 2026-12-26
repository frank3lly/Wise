import 'package:wise/features/reading/data/translation_service.dart';

/// Configurable in-memory translation service for widget tests.
class FakeTranslationService implements TranslationService {
  FakeTranslationService({
    this.result = const TranslationResult(
      translatedText: '',
      sourceLanguage: 'en',
      targetLanguage: 'es',
      status: TranslationStatus.error,
    ),
    this.handler,
  });

  TranslationResult result;
  Future<TranslationResult> Function(
    String text,
    String sourceLanguage,
    String targetLanguage,
  )?
  handler;

  final List<(String, String, String)> calls = [];

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    calls.add((text, sourceLanguage, targetLanguage));
    final custom = handler;
    if (custom != null) return custom(text, sourceLanguage, targetLanguage);
    return result;
  }
}
