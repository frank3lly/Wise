import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../data/translation_service.dart';

/// Opens the translation dialog for the current reader selection.
Future<void> showTranslateDialog(
  BuildContext context, {
  required TranslationService service,
  required String selectionText,
  String? languageHint,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => TranslateDialog(
      service: service,
      selectionText: selectionText,
      languageHint: languageHint,
    ),
  );
}

class TranslateDialog extends StatefulWidget {
  const TranslateDialog({
    super.key,
    required this.service,
    required this.selectionText,
    this.languageHint,
  });

  final TranslationService service;
  final String selectionText;
  final String? languageHint;

  @override
  State<TranslateDialog> createState() => _TranslateDialogState();
}

class _TranslateDialogState extends State<TranslateDialog> {
  late String _sourceLanguage;
  late String _targetLanguage;
  late Future<TranslationResult> _future;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _sourceLanguage = defaultTranslationSourceLanguage(widget.languageHint);
    _targetLanguage = defaultTranslationTargetLanguage(_sourceLanguage);
    _future = _translate();
  }

  Future<TranslationResult> _translate() {
    return widget.service.translate(
      text: widget.selectionText,
      sourceLanguage: _sourceLanguage,
      targetLanguage: _targetLanguage,
    );
  }

  void _retry() {
    setState(() {
      _copied = false;
      _future = _translate();
    });
  }

  void _changeSource(String? value) {
    if (value == null || value == _sourceLanguage) return;
    setState(() {
      if (value == _targetLanguage) {
        _targetLanguage = _sourceLanguage;
      }
      _sourceLanguage = value;
      _copied = false;
      _future = _translate();
    });
  }

  void _changeTarget(String? value) {
    if (value == null || value == _targetLanguage) return;
    setState(() {
      if (value == _sourceLanguage) {
        _sourceLanguage = _targetLanguage;
      }
      _targetLanguage = value;
      _copied = false;
      _future = _translate();
    });
  }

  Future<void> _copy(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (mounted) setState(() => _copied = true);
  }

  Widget _languageDropdown({
    required Key key,
    required String label,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    final theme = Theme.of(context);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space8,
          vertical: AppSpacing.space4,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: theme.colorScheme.outline,
            width: AppBorders.width,
          ),
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: key,
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: theme.scaffoldBackgroundColor,
          style: AppTypography.small.copyWith(
            color: theme.colorScheme.onSurface,
          ),
          items: [
            for (final language in translationLanguages)
              DropdownMenuItem<String>(
                value: language.code,
                child: Text(
                  language.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Dialog(
      key: const ValueKey('translate-dialog'),
      backgroundColor: theme.scaffoldBackgroundColor,
      insetPadding: const EdgeInsets.all(AppSpacing.space16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.space16,
                AppSpacing.space16,
                AppSpacing.space16,
                AppSpacing.space12,
              ),
              child: Text(
                'TRANSLATE',
                style: AppTypography.meta.copyWith(
                  color: muted,
                  letterSpacing: 2,
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: AppBorders.width,
              color: theme.colorScheme.outline,
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.space12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.selectionText.trim(),
                    key: const ValueKey('translate-source-text'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.small.copyWith(color: muted),
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Row(
                    children: [
                      Expanded(
                        child: _languageDropdown(
                          key: const ValueKey('translate-source-language'),
                          label: 'From',
                          value: _sourceLanguage,
                          onChanged: _changeSource,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.space8),
                      Expanded(
                        child: _languageDropdown(
                          key: const ValueKey('translate-target-language'),
                          label: 'To',
                          value: _targetLanguage,
                          onChanged: _changeTarget,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: AppBorders.width,
              color: theme.colorScheme.outline,
            ),
            Flexible(
              child: FutureBuilder<TranslationResult>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const _TranslationLoading();
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return _TranslationMessage(
                      key: const ValueKey('translate-error'),
                      icon: WiseIcons.alert,
                      message: 'The translation could not be loaded.',
                      foreground: foreground,
                      muted: muted,
                      onRetry: _retry,
                    );
                  }
                  final result = snapshot.data!;
                  switch (result.status) {
                    case TranslationStatus.success:
                      return _TranslationResultView(
                        result: result,
                        copied: _copied,
                        onCopy: () => _copy(result.translatedText),
                      );
                    case TranslationStatus.offline:
                      return _TranslationMessage(
                        key: const ValueKey('translate-offline'),
                        icon: WiseIcons.offline,
                        message: 'To use this feature you need an internet connection.',
                        foreground: foreground,
                        muted: muted,
                        onRetry: _retry,
                      );
                    case TranslationStatus.error:
                      return _TranslationMessage(
                        key: const ValueKey('translate-error'),
                        icon: WiseIcons.alert,
                        message: 'The translation could not be loaded.',
                        foreground: foreground,
                        muted: muted,
                        onRetry: _retry,
                      );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TranslationLoading extends StatelessWidget {
  const _TranslationLoading();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      key: const ValueKey('translate-loading'),
      padding: const EdgeInsets.all(AppSpacing.space32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          const SizedBox(height: AppSpacing.space16),
          Text(
            'Translating…',
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

class _TranslationResultView extends StatelessWidget {
  const _TranslationResultView({
    required this.result,
    required this.copied,
    required this.onCopy,
  });

  final TranslationResult result;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    return SingleChildScrollView(
      key: const ValueKey('translate-result'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            translationLanguageName(result.targetLanguage).toUpperCase(),
            key: const ValueKey('translate-result-language'),
            style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            result.translatedText,
            key: const ValueKey('translate-output-text'),
            style: AppTypography.body.copyWith(
              color: foreground,
              fontSize: 18,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.space16),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: const ValueKey('translate-copy'),
              onPressed: onCopy,
              icon: WiseIcon(copied ? WiseIcons.check : WiseIcons.copy, size: 16),
              label: Text(copied ? 'Copied' : 'Copy'),
              style: OutlinedButton.styleFrom(
                foregroundColor: foreground,
                side: BorderSide(color: outline, width: AppBorders.width),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
                minimumSize: const Size(48, 44),
                textStyle: AppTypography.small,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TranslationMessage extends StatelessWidget {
  const _TranslationMessage({
    super.key,
    required this.icon,
    required this.message,
    required this.foreground,
    required this.muted,
    this.onRetry,
  });

  final WiseIcons icon;
  final String message;
  final Color foreground;
  final Color muted;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.space32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WiseIcon(icon, size: 72, color: foreground),
          const SizedBox(height: AppSpacing.space16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(color: foreground),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.space16),
            OutlinedButton(
              key: const ValueKey('translate-retry'),
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                foregroundColor: foreground,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outline,
                  width: AppBorders.width,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
                minimumSize: const Size(48, 44),
                textStyle: AppTypography.small,
              ),
              child: const Text('Try again'),
            ),
          ],
          const SizedBox(height: AppSpacing.space8),
          Text(
            'Tap outside to close',
            style: AppTypography.meta.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}
