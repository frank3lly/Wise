import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../data/app_settings_repository.dart';
import '../domain/app_settings.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _serverController = TextEditingController();
  bool _hasLoadedSettings = false;
  String? _syncedServerUrl;
  String? _errorText;
  String? _message;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings = ref.read(appSettingsProvider).asData?.value;
      if (settings != null) _syncStoredSettings(settings);
    });
  }

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  void _syncStoredSettings(AppSettings settings) {
    final url = settings.serverUrl;
    if (!_hasLoadedSettings) {
      _hasLoadedSettings = true;
      _syncedServerUrl = url;
      _serverController.text = url ?? '';
      return;
    }
    if (url == _syncedServerUrl) return;
    _syncedServerUrl = url;
    _serverController.text = url ?? '';
  }

  void _retry() {
    ref.invalidate(appSettingsProvider);
  }

  Future<void> _saveServerAddress() async {
    final raw = _serverController.text;
    final String? normalized;
    try {
      normalized = normalizeServerUrl(raw);
    } on FormatException {
      setState(() {
        _errorText =
            'Enter an http:// or https:// address with a host and no query '
            'or fragment.';
        _message = null;
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
      _message = null;
    });
    try {
      await ref.read(appSettingsRepositoryProvider).saveServerUrl(raw);
      if (!mounted) return;
      final text = normalized ?? '';
      setState(() {
        _saving = false;
        _errorText = null;
        _syncedServerUrl = normalized;
        _serverController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        _message = normalized == null
            ? 'Saved. Wise stays local only.'
            : 'Server address saved on this device.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message =
            'The server address could not be saved. Your previous setting is '
            'unchanged.';
      });
    }
  }

  Future<void> _clearServerAddress() async {
    setState(() {
      _saving = true;
      _errorText = null;
      _message = null;
    });
    try {
      await ref.read(appSettingsRepositoryProvider).saveServerUrl(null);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = null;
        _syncedServerUrl = null;
        _serverController.clear();
        _message = 'Cleared. Wise is local only.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'The setting could not be cleared. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppSettings>>(appSettingsProvider, (previous, next) {
      next.whenData(_syncStoredSettings);
    });
    final settings = ref.watch(appSettingsProvider);

    return SectionScaffold(
      index: '04',
      title: 'Settings',
      description:
          'Wise works locally by default. The server is optional, chosen '
          'here and needed only for sync.',
      child: settings.when(
        loading: () => const _SettingsLoading(),
        error: (error, stackTrace) => _SettingsError(onRetry: _retry),
        data: (value) => _buildContent(context, value),
      ),
    );
  }

  Widget _buildContent(BuildContext context, AppSettings settings) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final storedUrl = settings.serverUrl;
    final hasValueToClear =
        storedUrl != null || _serverController.text.isNotEmpty;

    return Padding(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width >= AppBreakpoints.medium
            ? AppSpacing.space24
            : AppSpacing.space16,
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _SettingsPanel(
                children: [
                  Text(
                    storedUrl == null ? 'Local only' : 'Server address saved',
                    key: const ValueKey('settings-local-status'),
                    style: AppTypography.h3.copyWith(color: foreground),
                  ),
                  const SizedBox(height: AppSpacing.space8),
                  Text(
                    'Books, progress, annotations and reading sessions stay on '
                    'this device, and statistics are computed locally. A '
                    'server is optional and nothing in reading or statistics '
                    'waits for it.',
                    style: AppTypography.body.copyWith(color: muted),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space16),
              _SettingsPanel(
                children: [
                  Text(
                    'Optional server',
                    style: AppTypography.h3.copyWith(color: foreground),
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  TextFormField(
                    key: const ValueKey('settings-server-field'),
                    controller: _serverController,
                    enabled: !_saving,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    onChanged: (_) {
                      setState(() {
                        if (_errorText != null) _errorText = null;
                      });
                    },
                    style: AppTypography.body.copyWith(color: foreground),
                    decoration: InputDecoration(
                      labelText: 'Server address (optional)',
                      hintText: 'https://your-service.onrender.com',
                      helperText:
                          'Leave empty to keep Wise local only. Adding the '
                          'Render service URL stores it on this device for '
                          'sync in a later stage; nothing is sent to the '
                          'address yet.',
                      helperMaxLines: 5,
                      labelStyle: AppTypography.small.copyWith(color: muted),
                      hintStyle: AppTypography.small.copyWith(color: muted),
                      helperStyle: AppTypography.small.copyWith(color: muted),
                      border: OutlineInputBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(AppRadii.none),
                        ),
                        borderSide: BorderSide(
                          color: outline,
                          width: AppBorders.width,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(AppRadii.none),
                        ),
                        borderSide: BorderSide(
                          color: outline,
                          width: AppBorders.width,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(AppRadii.none),
                        ),
                        borderSide: BorderSide(
                          color: foreground,
                          width: AppBorders.width,
                        ),
                      ),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: AppSpacing.space8),
                    Text(
                      _errorText!,
                      key: const ValueKey('settings-server-error'),
                      style: AppTypography.small.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.space12),
                  Wrap(
                    spacing: AppSpacing.space12,
                    runSpacing: AppSpacing.space8,
                    children: [
                      FilledButton(
                        key: const ValueKey('settings-save-server'),
                        onPressed: _saving ? null : _saveServerAddress,
                        style: FilledButton.styleFrom(
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(AppRadii.none),
                            ),
                          ),
                          minimumSize: const Size(48, 48),
                          textStyle: AppTypography.small,
                        ),
                        child: const Text('Save address'),
                      ),
                      OutlinedButton(
                        key: const ValueKey('settings-clear-server'),
                        onPressed: _saving || !hasValueToClear
                            ? null
                            : _clearServerAddress,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: foreground,
                          side: BorderSide(
                            color: outline,
                            width: AppBorders.width,
                          ),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(AppRadii.none),
                            ),
                          ),
                          minimumSize: const Size(48, 48),
                          textStyle: AppTypography.small,
                        ),
                        child: const Text('Use local only'),
                      ),
                    ],
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: AppSpacing.space12),
                    Text(
                      _message!,
                      key: const ValueKey('settings-save-message'),
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.space16),
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _SettingsLoading extends StatelessWidget {
  const _SettingsLoading();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 320,
      child: Center(
        key: ValueKey('settings-loading'),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      ),
    );
  }
}

class _SettingsError extends StatelessWidget {
  const _SettingsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: Column(
        key: const ValueKey('settings-error'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Settings could not be loaded.',
            style: AppTypography.h2.copyWith(color: foreground),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'The local settings could not be read. Try again.',
            style: AppTypography.body.copyWith(color: muted),
          ),
          const SizedBox(height: AppSpacing.space24),
          OutlinedButton(
            key: const ValueKey('settings-retry'),
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              foregroundColor: foreground,
              side: BorderSide(color: theme.colorScheme.outline),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              minimumSize: const Size(48, 48),
              textStyle: AppTypography.small,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
