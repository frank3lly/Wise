import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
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
  late Future<DictionaryLookupResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _lookup();
  }

  Future<DictionaryLookupResult> _lookup() {
    return widget.service.lookup(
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
              child: FutureBuilder<DictionaryLookupResult>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const _DictionaryLoading();
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return _DictionaryMessage(
                      key: const ValueKey('dictionary-error'),
                      icon: Icons.error_outline,
                      message: 'The definition could not be loaded.',
                      foreground: foreground,
                      muted: muted,
                      onRetry: _retry,
                    );
                  }
                  final result = snapshot.data!;
                  switch (result.status) {
                    case DictionaryLookupStatus.found:
                      return _DictionaryResultView(result: result);
                    case DictionaryLookupStatus.offline:
                      return _DictionaryMessage(
                        key: const ValueKey('dictionary-offline'),
                        icon: Icons.wifi_off_rounded,
                        message: 'To use this feature you need an internet connection.',
                        foreground: foreground,
                        muted: muted,
                        onRetry: _retry,
                      );
                    case DictionaryLookupStatus.notFound:
                      final term = result.term.trim();
                      return _DictionaryMessage(
                        key: const ValueKey('dictionary-not-found'),
                        icon: Icons.menu_book_outlined,
                        message: term.isEmpty
                            ? 'No definition found for that selection.'
                            : 'No definition found for “$term”.',
                        foreground: foreground,
                        muted: muted,
                      );
                    case DictionaryLookupStatus.error:
                      return _DictionaryMessage(
                        key: const ValueKey('dictionary-error'),
                        icon: Icons.error_outline,
                        message: 'The definition could not be loaded.',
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

class _DictionaryResultView extends StatelessWidget {
  const _DictionaryResultView({required this.result});

  final DictionaryLookupResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    return SingleChildScrollView(
      key: const ValueKey('dictionary-result'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.term,
            key: const ValueKey('dictionary-word'),
            style: AppTypography.bookTitle.copyWith(
              fontSize: 24,
              height: 1.2,
              color: foreground,
            ),
          ),
          if (result.languageName != null) ...[
            const SizedBox(height: AppSpacing.space4),
            Text(
              result.languageName!.toUpperCase(),
              key: const ValueKey('dictionary-language'),
              style: AppTypography.meta.copyWith(
                color: muted,
                letterSpacing: 2,
              ),
            ),
          ],
          for (final entry in result.entries) ...[
            const SizedBox(height: AppSpacing.space16),
            Text(
              entry.partOfSpeech.toUpperCase(),
              style: AppTypography.meta.copyWith(
                color: muted,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: AppSpacing.space8),
            for (var index = 0; index < entry.definitions.length; index++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.space8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${index + 1}.',
                        style: AppTypography.small.copyWith(color: muted),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        entry.definitions[index],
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
            ],
            Divider(
              height: AppSpacing.space16,
              thickness: AppBorders.width,
              color: outline,
            ),
          ],
        ],
      ),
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

  final IconData icon;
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
          Icon(icon, size: 72, color: foreground),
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
