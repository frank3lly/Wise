import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/brand_marks.dart';
import '../../../design/sisyphus_motifs.dart';
import '../../../design/tokens.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../../library/data/library_providers.dart';
import '../../reading/data/reader_preferences_repository.dart';
import '../../reading/domain/reader_preferences.dart';
import '../../reading/presentation/widgets/reader_theme_picker.dart';
import '../data/app_settings_repository.dart';
import '../domain/app_settings.dart';

const String _appVersion = '1.0.0';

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
  String? _preferenceMessage;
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

  Future<void> _changePreferences(ReaderPreferences preferences) async {
    try {
      await ref.read(readerPreferencesRepositoryProvider).save(preferences);
      if (mounted && _preferenceMessage != null) {
        setState(() => _preferenceMessage = null);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preferenceMessage = 'Reading preferences could not be saved.';
        });
      }
    }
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
            : 'Server address saved.';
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
      title: 'Settings',
      child: settings.when(
        loading: () => const _SettingsLoading(),
        error: (error, stackTrace) => _SettingsError(onRetry: _retry),
        data: (value) => _buildContent(context, value),
      ),
    );
  }

  Widget _buildContent(BuildContext context, AppSettings settings) {
    final preferences =
        ref.watch(readerPreferencesProvider).asData?.value ??
        ReaderPreferences.defaults;
    final bookCount = ref.watch(activeBookCountProvider) ?? 0;
    final bytes = ref.watch(activeBookBytesProvider).asData?.value ?? 0;

    final readingPanel = _SettingsPanel(
      panelKey: const ValueKey('settings-reading-panel'),
      title: 'Reading',
      trailing: 'Applies to this device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Reading surface',
            style: AppTypography.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.space4),
          Text(
            'Chrome stays monochrome. The page can change temperature.',
            style: AppTypography.small.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space12),
          ReaderThemePicker(
            key: const ValueKey('settings-theme-picker'),
            keyPrefix: 'settings-theme',
            selected: preferences.theme,
            onSelected: (theme) =>
                _changePreferences(preferences.copyWith(theme: theme)),
          ),
          const SizedBox(height: AppSpacing.space16),
          Text(
            'Type size',
            style: AppTypography.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.space4),
          Text(
            'Reader text only.',
            style: AppTypography.small.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space12),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space8,
            children: [
              for (final option in const [
                ('S', 16.0),
                ('M', 19.0),
                ('L', 22.0),
                ('XL', 25.0),
              ])
                _ScaleButton(
                  key: ValueKey('settings-font-size-${option.$2.round()}'),
                  label: option.$1,
                  selected: (preferences.fontSize - option.$2).abs() < 0.01,
                  onTap: () => _changePreferences(
                    preferences.copyWith(fontSize: option.$2),
                  ),
                ),
            ],
          ),
          if (_preferenceMessage != null) ...[
            const SizedBox(height: AppSpacing.space8),
            Text(
              _preferenceMessage!,
              style: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    final storagePanel = _SettingsPanel(
      panelKey: const ValueKey('settings-storage-panel'),
      title: 'Storage',
      trailing: '$bookCount ${bookCount == 1 ? 'book' : 'books'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$bookCount ${bookCount == 1 ? 'book' : 'books'} · '
            '${_formatStorageSize(bytes)}',
            key: const ValueKey('settings-storage-summary'),
            style: AppTypography.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );

    final serverPanel = _SettingsPanel(
      panelKey: const ValueKey('settings-server-panel'),
      title: 'Optional server',
      trailing: settings.serverUrl == null ? 'Local only' : 'Configured',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            settings.serverUrl == null ? 'Local only' : 'Server address saved',
            key: const ValueKey('settings-local-status'),
            style: AppTypography.h3.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'Books, progress, annotations and reading sessions stay on this '
            'device, and statistics are computed locally.',
            style: AppTypography.body.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space16),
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
            style: AppTypography.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              labelText: 'Server address (optional)',
              hintText: 'https://your-server.example.com',
              helperText:
                  'Leave empty for local only. Any server matching the Wise '
                  'API works; nothing is sent yet.',
              helperMaxLines: 4,
              labelStyle: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              hintStyle: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              helperStyle: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              border: _fieldBorder(Theme.of(context).colorScheme.outline),
              enabledBorder: _fieldBorder(
                Theme.of(context).colorScheme.outline,
              ),
              focusedBorder: _fieldBorder(
                Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: AppSpacing.space8),
            Text(
              _errorText!,
              key: const ValueKey('settings-server-error'),
              style: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.error,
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
                  foregroundColor: AppColors.ink,
                  backgroundColor: AppColors.paper,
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
                onPressed:
                    _saving ||
                        (settings.serverUrl == null &&
                            _serverController.text.isEmpty)
                    ? null
                    : _clearServerAddress,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outline,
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
              style: AppTypography.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    final aboutPanel = _SettingsPanel(
      panelKey: const ValueKey('settings-about-panel'),
      title: 'About',
      trailing: 'WISE',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const WiseStencilMark(size: 44),
              const SizedBox(width: AppSpacing.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Wise',
                      style: AppTypography.bookTitle.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space4),
                    BoulderTagline(
                      key: const ValueKey('settings-about-tagline'),
                      style: AppTypography.meta.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space16),
          Text(
            'Version $_appVersion',
            key: const ValueKey('settings-about-version'),
            style: AppTypography.small.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.space12),
          const SlopeRule(height: 14),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final content = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        readingPanel,
                        const SizedBox(height: AppSpacing.space16),
                        storagePanel,
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space16),
                  Expanded(
                    child: Column(
                      children: [
                        serverPanel,
                        const SizedBox(height: AppSpacing.space16),
                        aboutPanel,
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  serverPanel,
                  const SizedBox(height: AppSpacing.space16),
                  readingPanel,
                  const SizedBox(height: AppSpacing.space16),
                  storagePanel,
                  const SizedBox(height: AppSpacing.space16),
                  aboutPanel,
                ],
              );

        return Padding(
          padding: EdgeInsets.all(
            wide ? AppSpacing.space24 : AppSpacing.space16,
          ),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: content,
            ),
          ),
        );
      },
    );
  }

  OutlineInputBorder _fieldBorder(Color color) {
    return OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadii.none)),
      borderSide: BorderSide(color: color, width: AppBorders.width),
    );
  }
}

String _formatStorageSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kilobytes = bytes / 1024;
  if (kilobytes < 1024) {
    return '${kilobytes.toStringAsFixed(kilobytes >= 100 ? 0 : 1)} KB';
  }
  final megabytes = kilobytes / 1024;
  if (megabytes < 1024) {
    return '${megabytes.toStringAsFixed(megabytes >= 10 ? 0 : 1)} MB';
  }
  final gigabytes = megabytes / 1024;
  return '${gigabytes.toStringAsFixed(1)} GB';
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.panelKey,
    required this.title,
    required this.trailing,
    required this.child,
  });

  final Key panelKey;
  final String title;
  final String trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Container(
      key: panelKey,
      decoration: BoxDecoration(
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.space16,
              vertical: AppSpacing.space12,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    style: AppTypography.meta.copyWith(
                      color: theme.colorScheme.onSurface,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.space8),
                Flexible(
                  child: Text(
                    trailing.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: AppTypography.micro.copyWith(
                      color: muted,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: AppBorders.width,
            thickness: AppBorders.width,
            color: outline,
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.space16),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _ScaleButton extends StatelessWidget {
  const _ScaleButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Type size $label',
      child: Material(
        color: selected ? foreground : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? foreground : outline,
                width: AppBorders.width,
              ),
            ),
            child: Text(
              label,
              style: AppTypography.small.copyWith(
                color: selected ? theme.scaffoldBackgroundColor : foreground,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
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
