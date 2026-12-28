import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../data/dictionary_service.dart';

/// Opens the dictionary lookup dialog for a selected word or phrase.
Future<void> showDictionaryLookupDialog(
  BuildContext context, {
  required DictionaryService service,
  required String selectionText,
  String? languageHint,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => DictionaryLookupDialog(
      service: service,
      selectionText: selectionText,
      languageHint: languageHint,
    ),
  );
}

class DictionaryLookupDialog extends StatefulWidget {
  const DictionaryLookupDialog({
    super.key,
    required this.service,
    required this.selectionText,
    this.languageHint,
  });

  final DictionaryService service;
  final String selectionText;
  final String? languageHint;

  @override
  State<DictionaryLookupDialog> createState() => _DictionaryLookupDialogState();
}

class _DictionaryLookupDialogState extends State<DictionaryLookupDialog> {
  late Future<List<DictionaryLookupResult>> _future;

  @override
  void initState() {
    super.initState();
    _future = _lookup();
  }

  Future<List<DictionaryLookupResult>> _lookup() {
    return widget.service.lookupSelection(
      widget.selectionText,
      languageHint: widget.languageHint,
    );
  }

  void _retry() {
    setState(() => _future = _lookup());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Dialog(
      key: const ValueKey('dictionary-dialog'),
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
                'DICTIONARY',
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
            Flexible(
              child: FutureBuilder<List<DictionaryLookupResult>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const _DictionaryLoading();
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-error'),
                      icon: WiseIcons.alert,
                      message: 'The definition could not be loaded.',
                      foreground: foreground,
                      muted: muted,
                      onRetry: _retry,
                    );
                  }
                  final results = snapshot.data!;
                  if (results.isEmpty) {
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-not-found'),
                      icon: WiseIcons.reading,
                      message: 'No definition found for that selection.',
                      foreground: foreground,
                      muted: muted,
                    );
                  }
                  if (results.every(
                    (result) => result.status == DictionaryLookupStatus.offline,
                  )) {
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-offline'),
                      icon: WiseIcons.offline,
                      message: 'To use this feature you need an internet connection.',
                      foreground: foreground,
                      muted: muted,
                      onRetry: _retry,
                    );
                  }
                  if (results.every(
                    (result) => result.status == DictionaryLookupStatus.error,
                  )) {
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-error'),
                      icon: WiseIcons.alert,
                      message: 'The definition could not be loaded.',
                      foreground: foreground,
                      muted: muted,
                      onRetry: _retry,
                    );
                  }
                  if (results.every(
                    (result) =>
                        result.status == DictionaryLookupStatus.notFound,
                  )) {
                    final terms = results
                        .map((result) => result.term.trim())
                        .where((term) => term.isNotEmpty)
                        .join(', ');
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-not-found'),
                      icon: WiseIcons.reading,
                      message: terms.isEmpty
                          ? 'No definition found for that selection.'
                          : 'No definition found for “$terms”.',
                      foreground: foreground,
                      muted: muted,
                    );
                  }
                  return _DictionaryResultsView(results: results);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DictionaryLoading extends StatelessWidget {
  const _DictionaryLoading();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      key: const ValueKey('dictionary-loading'),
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
            'Looking up…',
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

class _DictionaryResultsView extends StatelessWidget {
  const _DictionaryResultsView({required this.results});

  final List<DictionaryLookupResult> results;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    return SingleChildScrollView(
      key: const ValueKey('dictionary-result'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < results.length; index++) ...[
            if (index > 0)
              Divider(
                height: AppSpacing.space24,
                thickness: AppBorders.width,
                color: outline,
              ),
            _DictionaryTermResult(index: index, result: results[index]),
          ],
        ],
      ),
    );
  }
}

class _DictionaryTermResult extends StatelessWidget {
  const _DictionaryTermResult({required this.index, required this.result});

  final int index;
  final DictionaryLookupResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final wordKey = index == 0
        ? const ValueKey('dictionary-word')
        : ValueKey('dictionary-word-$index');
    final languageKey = index == 0
        ? const ValueKey('dictionary-language')
        : ValueKey('dictionary-language-$index');

    Widget wordHeader() => Text(
      result.term,
      key: wordKey,
      style: AppTypography.bookTitle.copyWith(
        fontSize: index == 0 ? 24 : 21,
        height: 1.2,
        color: foreground,
      ),
    );

    if (result.status == DictionaryLookupStatus.notFound) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          wordHeader(),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'No definition found.',
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      );
    }
    if (result.status == DictionaryLookupStatus.offline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          wordHeader(),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'To use this feature you need an internet connection.',
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      );
    }
    if (result.status == DictionaryLookupStatus.error) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          wordHeader(),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'The definition could not be loaded.',
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        wordHeader(),
        if (result.languageName != null) ...[
          const SizedBox(height: AppSpacing.space4),
          Text(
            result.languageName!.toUpperCase(),
            key: languageKey,
            style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
          ),
        ],
        for (final entry in result.entries) ...[
          const SizedBox(height: AppSpacing.space16),
          Text(
            entry.partOfSpeech.toUpperCase(),
            style: AppTypography.meta.copyWith(color: muted, letterSpacing: 2),
          ),
          const SizedBox(height: AppSpacing.space8),
          for (
            var defIndex = 0;
            defIndex < entry.definitions.length;
            defIndex++
          )
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.space8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${defIndex + 1}.',
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entry.definitions[defIndex],
                      style: AppTypography.body.copyWith(
                        color: foreground,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Divider(
            height: AppSpacing.space16,
            thickness: AppBorders.width,
            color: outline,
          ),
        ],
      ],
    );
  }
}

class _DictionaryMessage extends StatelessWidget {
  const _DictionaryMessage({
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
              key: const ValueKey('dictionary-retry'),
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
