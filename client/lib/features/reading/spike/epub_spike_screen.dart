import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../library/data/library_providers.dart';
import '../../library/domain/book_details.dart';
import '../../library/domain/book_format.dart';
import 'epub_spike_server.dart';

const Map<String, Map<String, String>> _spikeThemes = {
  'night': {
    'background': '#0A0A0A',
    'text': '#E8E4D8',
    'muted': '#8A8A8A',
    'line': '#262626',
    'link': '#8A8A8A',
  },
  'light': {
    'background': '#FFFFFF',
    'text': '#111111',
    'muted': '#6F6F6F',
    'line': '#D8D8D8',
    'link': '#6F6F6F',
  },
  'sepia': {
    'background': '#F3E9D6',
    'text': '#2A2118',
    'muted': '#7B6A54',
    'line': '#D8C7AA',
    'link': '#7B6A54',
  },
};

/// A debug-only screen that loads one EPUB through the spike host.
class EpubSpikeScreen extends ConsumerWidget {
  const EpubSpikeScreen({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(bookDetailsProvider(bookId));
    final storage = ref.watch(bookStorageProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: details.when(
          loading: () => const _SpikeMessage(
            title: 'EPUB ENGINE SPIKE',
            message: 'Loading the book record…',
          ),
          error: (error, stackTrace) => _SpikeMessage(
            title: 'EPUB ENGINE SPIKE',
            message: 'The book record could not be read.',
            onBack: () => _goBack(context),
          ),
          data: (book) {
            if (book == null) {
              return _SpikeMessage(
                title: 'EPUB ENGINE SPIKE',
                message: 'This book is not in the library.',
                onBack: () => _goBack(context),
              );
            }
            if (book.format != BookFormat.epub) {
              return _SpikeMessage(
                title: 'EPUB ENGINE SPIKE',
                message: 'The spike only opens EPUB books.',
                onBack: () => _goBack(context),
              );
            }
            return storage.when(
              loading: () => const _SpikeMessage(
                title: 'EPUB ENGINE SPIKE',
                message: 'Loading local storage…',
              ),
              error: (error, stackTrace) => _SpikeMessage(
                title: 'EPUB ENGINE SPIKE',
                message: 'The local storage could not be read.',
                onBack: () => _goBack(context),
              ),
              data: (bookStorage) {
                final file = bookStorage.resolve(book.filePath);
                if (!file.existsSync()) {
                  return _SpikeMessage(
                    title: 'EPUB ENGINE SPIKE',
                    message: 'The EPUB file is missing from this device.',
                    onBack: () => _goBack(context),
                  );
                }
                return _EpubSpikeHost(book: book, filePath: file.path);
              },
            );
          },
        ),
      ),
    );
  }

  static void _goBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }
}

class _SpikeMessage extends StatelessWidget {
  const _SpikeMessage({
    required this.title,
    required this.message,
    this.onBack,
  });

  final String title;
  final String message;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: AppTypography.meta.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: AppSpacing.space12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            if (onBack != null) ...[
              const SizedBox(height: AppSpacing.space24),
              OutlinedButton(onPressed: onBack, child: const Text('Back')),
            ],
          ],
        ),
      ),
    );
  }
}

class _EpubSpikeHost extends StatefulWidget {
  const _EpubSpikeHost({required this.book, required this.filePath});

  final BookDetails book;
  final String filePath;

  @override
  State<_EpubSpikeHost> createState() => _EpubSpikeHostState();
}

class _EpubSpikeHostState extends State<_EpubSpikeHost> {
  static final Map<String, String> _lastCfiByBook = {};

  late final EpubSpikeServer _server;
  Uri? _origin;
  Uri? _pageUri;
  Uri? _bookUri;
  String? _fatalError;
  InAppWebViewController? _webController;
  bool _openSent = false;
  bool _bookReady = false;

  final List<String> _diagnostics = [];
  final List<Map<String, dynamic>> _tocEntries = [];
  String? _metadataLine;
  String? _cfi;
  double _fraction = 0;
  int _sectionIndex = 0;
  String? _chapterLabel;
  String? _selectionText;
  String? _selectionCfi;
  String? _selectionCfiRange;
  int? _selectionSectionIndex;
  String? _searchQuery;
  bool _searching = false;
  double? _searchProgress;
  final List<Map<String, dynamic>> _searchResults = [];
  int _currentMatchIndex = -1;
  String? _errorMessage;
  int _blockedCount = 0;
  int _scriptEventCount = 0;
  String? _debugHighlightId;
  String? _debugHighlightRange;
  String? _lastTap;

  double _fontSize = 19;
  double _lineHeight = 1.85;
  String _margin = 'standard';
  String _themeName = 'night';

  final TextEditingController _searchField = TextEditingController();
  final TextEditingController _targetField = TextEditingController();

  @override
  void initState() {
    super.initState();
    _server = EpubSpikeServer(
      bookFile: File(widget.filePath),
      loadAsset: (key) async {
        final data = await rootBundle.load(key);
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      },
    );
    unawaited(_startServer());
  }

  Future<void> _startServer() async {
    try {
      await _server.start();
      if (!mounted) {
        await _server.close();
        return;
      }
      setState(() {
        _origin = _server.origin;
        _pageUri = _server.pageUri;
        _bookUri = _server.bookUri;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _fatalError = 'The loopback EPUB host could not be started.',
      );
      await _server.close();
    }
  }

  @override
  void dispose() {
    _searchField.dispose();
    _targetField.dispose();
    unawaited(_server.close());
    super.dispose();
  }

  bool _isLoopbackOrigin(WebUri? url) {
    if (url == null) return false;
    final origin = _origin;
    if (origin == null) return false;
    return url.scheme == 'http' &&
        url.host == origin.host &&
        url.port == origin.port;
  }

  bool _isAllowedNavigation(WebUri? url) {
    if (url == null) return false;
    if (_isLoopbackOrigin(url)) return true;
    final origin = _origin;
    if (origin == null) return false;
    final text = url.toString();
    if (url.scheme == 'blob') {
      return text.startsWith('blob:${origin.toString()}');
    }
    return url.scheme == 'about' && text == 'about:blank';
  }

  bool _isAllowedResource(WebUri url, {required bool isMainFrame}) {
    if (_isLoopbackOrigin(url)) return true;
    final origin = _origin;
    if (origin == null) return false;
    if (url.scheme == 'data' || url.scheme == 'about') return true;
    if (url.scheme == 'blob') {
      return url.toString().startsWith('blob:${origin.toString()}');
    }
    return false;
  }

  void _record(String message) {
    if (!mounted) return;
    setState(() {
      _diagnostics.insert(0, message);
      if (_diagnostics.length > 12) {
        _diagnostics.removeRange(12, _diagnostics.length);
      }
    });
  }

  void _sendCommand(Map<String, Object?> command) {
    final controller = _webController;
    if (controller == null) return;
    final payload = jsonEncode(jsonEncode(command));
    unawaited(
      controller.evaluateJavascript(
        source: 'window.wiseEpubBridge?.receive($payload);',
      ),
    );
  }

  void _sendOpen() {
    final bookUri = _bookUri;
    if (bookUri == null || _openSent) return;
    _openSent = true;
    _sendCommand({'type': 'open', 'bookUrl': bookUri.toString()});
  }

  void _sendStyle() {
    final theme = _spikeThemes[_themeName]!;
    _sendCommand({
      'type': 'style',
      'fontSize': _fontSize,
      'lineHeight': _lineHeight,
      'margin': _margin,
      'fontFamily': 'Literata',
      'theme': {'name': _themeName, ...theme},
    });
  }

  void _onBridgeMessage(List<dynamic> args) {
    if (args.isEmpty) {
      _record('Malformed bridge payload ignored.');
      return;
    }
    Map<String, dynamic>? parsed;
    final raw = args.first;
    try {
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) parsed = Map<String, dynamic>.from(decoded);
      } else if (raw is Map) {
        parsed = Map<String, dynamic>.from(raw);
      }
    } catch (_) {
      parsed = null;
    }
    if (parsed == null || parsed['type'] is! String) {
      _record('Malformed bridge payload ignored.');
      return;
    }
    if (!mounted) return;
    final payload = parsed;
    final type = payload['type'] as String;

    switch (type) {
      case 'pageReady':
        if (!_openSent) {
          _record('Bridge page ready.');
          _sendOpen();
        }
        return;
      case 'ready':
        final metadata = payload['metadata'];
        final title = metadata is Map
            ? (metadata['title']?.toString() ?? '')
            : '';
        final author = metadata is Map
            ? (metadata['author']?.toString() ?? '')
            : '';
        final toc = payload['toc'];
        final entries = <Map<String, dynamic>>[];
        _flattenToc(toc, entries);
        setState(() {
          _bookReady = true;
          _metadataLine = [
            if (title.isNotEmpty) title,
            if (author.isNotEmpty) author,
          ].join(' · ');
          _tocEntries
            ..clear()
            ..addAll(entries);
          _errorMessage = null;
        });
        _record('Book ready with ${_tocEntries.length} TOC entries.');
        _sendStyle();
        final savedCfi = _lastCfiByBook[widget.book.id];
        if (savedCfi != null && savedCfi.isNotEmpty) {
          _sendCommand({'type': 'goTo', 'target': savedCfi});
          _record('Restoring saved CFI.');
        }
        return;
      case 'relocated':
        final cfi = payload['cfi'];
        if (cfi is! String || cfi.isEmpty) return;
        final fraction = payload['fraction'];
        final section = payload['sectionIndex'];
        final label = payload['chapterLabel'];
        setState(() {
          _cfi = cfi;
          _fraction = fraction is num ? fraction.toDouble().clamp(0.0, 1.0) : 0;
          _sectionIndex = section is num ? section.toInt() : 0;
          _chapterLabel = label is String && label.isNotEmpty ? label : null;
        });
        _lastCfiByBook[widget.book.id] = cfi;
        _record(
          'Relocated §$_sectionIndex '
          '${(_fraction * 100).toStringAsFixed(1)}%',
        );
        return;
      case 'selection':
        final text = payload['text'];
        final cfiRange = payload['cfiRange'];
        final cfi = payload['cfi'];
        final section = payload['sectionIndex'];
        setState(() {
          _selectionText = text is String && text.trim().isNotEmpty
              ? text.trim()
              : null;
          _selectionCfiRange = cfiRange is String ? cfiRange : null;
          _selectionCfi = cfi is String ? cfi : null;
          _selectionSectionIndex = section is num ? section.toInt() : null;
        });
        if (_selectionText != null) {
          _record(
            'Selection (§${_selectionSectionIndex ?? 0}, '
            '${_selectionText!.length} chars) '
            '${_selectionCfi ?? ''} -> ${_selectionCfiRange ?? ''}',
          );
        }
        return;
      case 'searchStarted':
        setState(() {
          _searchQuery = payload['query']?.toString();
          _searching = true;
          _searchProgress = 0;
          _searchResults.clear();
          _currentMatchIndex = -1;
        });
        _record('Searching for "${_searchQuery ?? ''}".');
        return;
      case 'searchProgress':
        final progress = payload['progress'];
        setState(() {
          _searching = true;
          _searchProgress = progress is num
              ? progress.toDouble().clamp(0.0, 1.0)
              : null;
        });
        return;
      case 'searchResults':
        final results = payload['results'];
        setState(() {
          if (results is List) {
            for (final result in results) {
              if (result is Map) {
                _searchResults.add(Map<String, dynamic>.from(result));
              }
            }
          }
          if (_currentMatchIndex < 0 && _searchResults.isNotEmpty) {
            _currentMatchIndex = 0;
          }
        });
        _record('Search results: ${_searchResults.length}.');
        return;
      case 'searchComplete':
        setState(() {
          _searching = false;
          _searchProgress = 1;
        });
        _record('Search complete: ${_searchResults.length} matches.');
        return;
      case 'searchCleared':
        setState(() {
          _searching = false;
          _searchQuery = null;
          _searchProgress = null;
          _searchResults.clear();
          _currentMatchIndex = -1;
        });
        _record('Search cleared.');
        return;
      case 'annotationTap':
        setState(() => _lastTap = payload['cfiRange']?.toString());
        _record('Annotation tapped: ${_lastTap ?? ''}');
        return;
      case 'blockedNavigation':
        setState(() => _blockedCount++);
        _record('Blocked navigation: ${payload['url'] ?? ''}');
        return;
      case 'scriptExecuted':
        setState(() => _scriptEventCount++);
        _errorMessage = 'SCRIPT EXECUTED';
        _record('SCRIPT EXECUTED — the scripted fixture was not blocked!');
        return;
      case 'toc':
        final entries = <Map<String, dynamic>>[];
        _flattenToc(payload['toc'], entries);
        setState(() {
          _tocEntries
            ..clear()
            ..addAll(entries);
        });
        return;
      case 'closed':
        setState(() => _bookReady = false);
        _record('Bridge closed.');
        return;
      case 'error':
        final message = payload['message']?.toString() ?? 'Unknown error';
        final command = payload['command']?.toString();
        setState(
          () =>
              _errorMessage = command == null ? message : '$command: $message',
        );
        _record('Bridge error: ${_errorMessage!}');
        return;
      default:
        _record('Bridge event: $type');
        return;
    }
  }

  void _flattenToc(Object? toc, List<Map<String, dynamic>> out) {
    if (toc is! List) return;
    for (final item in toc) {
      if (item is! Map) continue;
      final label = item['label']?.toString() ?? '';
      final href = item['href'];
      final children = item['children'];
      if (href is String && href.isNotEmpty) {
        out.add({'label': label, 'href': href});
      }
      _flattenToc(children, out);
    }
  }

  void _goToNextMatch() {
    if (_searchResults.isEmpty) return;
    final next = (_currentMatchIndex + 1) % _searchResults.length;
    setState(() => _currentMatchIndex = next);
    _sendCommand({
      'type': 'goToSearchResult',
      'cfi': _searchResults[next]['cfi'],
    });
  }

  void _goToPreviousMatch() {
    if (_searchResults.isEmpty) return;
    final previous =
        (_currentMatchIndex - 1 + _searchResults.length) %
        _searchResults.length;
    setState(() => _currentMatchIndex = previous);
    _sendCommand({
      'type': 'goToSearchResult',
      'cfi': _searchResults[previous]['cfi'],
    });
  }

  void _cycleMargin() {
    const order = ['narrow', 'standard', 'wide'];
    final index = order.indexOf(_margin);
    setState(() => _margin = order[(index + 1) % order.length]);
    _sendStyle();
  }

  void _cycleTheme() {
    const order = ['night', 'light', 'sepia'];
    final index = order.indexOf(_themeName);
    setState(() => _themeName = order[(index + 1) % order.length]);
    _sendStyle();
  }

  void _addDebugHighlight() {
    final range = _selectionCfiRange;
    if (range == null) return;
    final id = 'debug-${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _debugHighlightId = id;
      _debugHighlightRange = range;
    });
    _sendCommand({
      'type': 'addDebugHighlight',
      'id': id,
      'cfiRange': range,
      'color': '#F2C94C',
      'note': _selectionText,
    });
    _sendCommand({'type': 'deselect'});
    _record('Added debug highlight.');
  }

  void _removeDebugHighlight() {
    final id = _debugHighlightId;
    if (id == null) return;
    _sendCommand({'type': 'removeDebugHighlight', 'id': id});
    setState(() {
      _debugHighlightId = null;
      _debugHighlightRange = null;
    });
    _record('Removed debug highlight.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space4,
            AppSpacing.space4,
            AppSpacing.space16,
            AppSpacing.space4,
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: () {
                  final router = GoRouter.of(context);
                  if (router.canPop()) {
                    router.pop();
                  } else {
                    router.go('/library');
                  }
                },
                icon: const Icon(Icons.arrow_back, size: 20),
              ),
              const SizedBox(width: AppSpacing.space4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'EPUB ENGINE SPIKE',
                      style: AppTypography.meta.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        letterSpacing: 2,
                      ),
                    ),
                    Text(
                      widget.book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bookTitle.copyWith(fontSize: 16),
                    ),
                  ],
                ),
              ),
              Text(
                _bookReady ? 'READY' : 'LOADING',
                style: AppTypography.meta.copyWith(
                  color: _bookReady
                      ? AppColors.highlightGreen
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildSurface()),
        Container(
          height: 248,
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.outline,
                width: AppBorders.width,
              ),
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.space8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _metadataLine ?? 'Waiting for the EPUB engine…',
                  style: AppTypography.small.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.space4),
                Wrap(
                  spacing: AppSpacing.space4,
                  runSpacing: AppSpacing.space4,
                  children: [
                    _SpikeButton(
                      label: 'Prev',
                      onPressed: _bookReady
                          ? () => _sendCommand({'type': 'previous'})
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Next',
                      onPressed: _bookReady
                          ? () => _sendCommand({'type': 'next'})
                          : null,
                    ),
                    _SpikeButton(
                      label: 'A-',
                      onPressed: _bookReady
                          ? () {
                              setState(
                                () => _fontSize = (_fontSize - 1)
                                    .clamp(14, 28)
                                    .toDouble(),
                              );
                              _sendStyle();
                            }
                          : null,
                    ),
                    _SpikeButton(
                      label: 'A+',
                      onPressed: _bookReady
                          ? () {
                              setState(
                                () => _fontSize = (_fontSize + 1)
                                    .clamp(14, 28)
                                    .toDouble(),
                              );
                              _sendStyle();
                            }
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Line-',
                      onPressed: _bookReady
                          ? () {
                              setState(
                                () => _lineHeight = (_lineHeight - 0.05).clamp(
                                  1.3,
                                  2.2,
                                ),
                              );
                              _sendStyle();
                            }
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Line+',
                      onPressed: _bookReady
                          ? () {
                              setState(
                                () => _lineHeight = (_lineHeight + 0.05).clamp(
                                  1.3,
                                  2.2,
                                ),
                              );
                              _sendStyle();
                            }
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Margin: $_margin',
                      onPressed: _bookReady ? _cycleMargin : null,
                    ),
                    _SpikeButton(
                      label: 'Theme: $_themeName',
                      onPressed: _bookReady ? _cycleTheme : null,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space4),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchField,
                          style: AppTypography.small,
                          decoration: const InputDecoration(
                            hintText: 'Search text',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.space8,
                              vertical: AppSpacing.space8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(AppRadii.none),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.space4),
                    _SpikeButton(
                      label: 'Search',
                      onPressed: _bookReady
                          ? () {
                              final query = _searchField.text.trim();
                              if (query.isEmpty) return;
                              _sendCommand({'type': 'search', 'query': query});
                            }
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Clear',
                      onPressed: _bookReady
                          ? () {
                              _searchField.clear();
                              _sendCommand({'type': 'clearSearch'});
                            }
                          : null,
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppSpacing.space4,
                  runSpacing: AppSpacing.space4,
                  children: [
                    _SpikeButton(
                      label: 'Match prev',
                      onPressed: _searchResults.isNotEmpty
                          ? _goToPreviousMatch
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Match next',
                      onPressed: _searchResults.isNotEmpty
                          ? _goToNextMatch
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Highlight selection',
                      onPressed: _selectionCfiRange != null
                          ? _addDebugHighlight
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Remove highlight',
                      onPressed: _debugHighlightId != null
                          ? _removeDebugHighlight
                          : null,
                    ),
                    _SpikeButton(
                      label: 'Deselect',
                      onPressed: _bookReady
                          ? () => _sendCommand({'type': 'deselect'})
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space4),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _targetField,
                          style: AppTypography.small,
                          decoration: const InputDecoration(
                            hintText: 'CFI or chapter href',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.space8,
                              vertical: AppSpacing.space8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(AppRadii.none),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.space4),
                    _SpikeButton(
                      label: 'Go',
                      onPressed: _bookReady
                          ? () {
                              final target = _targetField.text.trim();
                              if (target.isEmpty) return;
                              _sendCommand({'type': 'goTo', 'target': target});
                            }
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space4),
                Text(
                  'Chapter: ${_chapterLabel ?? '—'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.micro.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'CFI: ${_cfi ?? '—'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.micro.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Selection: ${_selectionText ?? '—'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.micro.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Search: ${_searchQuery ?? '—'} ${_searching ? '(${_searchProgress == null ? '…' : '${(_searchProgress! * 100).round()}%'})' : ''} '
                  '${_searchResults.isEmpty ? '' : '${_currentMatchIndex + 1}/${_searchResults.length}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.micro.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_errorMessage != null)
                  Text(
                    _errorMessage!,
                    key: const ValueKey('epub-spike-error'),
                    style: AppTypography.micro.copyWith(
                      color: AppColors.highlightPink,
                    ),
                  ),
                if (_tocEntries.isNotEmpty)
                  Wrap(
                    spacing: AppSpacing.space4,
                    runSpacing: 0,
                    children: [
                      for (final entry in _tocEntries)
                        InkWell(
                          onTap: _bookReady
                              ? () => _sendCommand({
                                  'type': 'goTo',
                                  'target': entry['href'],
                                })
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.space4,
                              vertical: 2,
                            ),
                            child: Text(
                              entry['label']?.toString() ?? '',
                              style: AppTypography.micro.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                Text(
                  'Blocked: $_blockedCount · Script events: $_scriptEventCount'
                  ' · Highlights: ${_debugHighlightRange == null ? 0 : 1}',
                  style: AppTypography.micro.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_diagnostics.isNotEmpty)
                  Text(
                    _diagnostics.take(3).join('\n'),
                    style: AppTypography.micro.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSurface() {
    if (_fatalError != null) {
      return _SpikeMessage(
        title: 'EPUB ENGINE SPIKE',
        message: _fatalError!,
        onBack: () {
          final router = GoRouter.of(context);
          if (router.canPop()) {
            router.pop();
          } else {
            router.go('/library');
          }
        },
      );
    }
    final pageUri = _pageUri;
    if (pageUri == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
            SizedBox(height: AppSpacing.space12),
            Text('Starting the local EPUB host…'),
          ],
        ),
      );
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(pageUri.toString())),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        supportZoom: false,
        builtInZoomControls: false,
        displayZoomControls: false,
        disableVerticalScroll: true,
        disableHorizontalScroll: true,
        verticalScrollBarEnabled: false,
        horizontalScrollBarEnabled: false,
        useShouldOverrideUrlLoading: true,
        useShouldInterceptRequest: true,
        cacheEnabled: false,
        clearCache: true,
        mediaPlaybackRequiresUserGesture: true,
        supportMultipleWindows: false,
        disallowOverScroll: true,
        isInspectable: false,
      ),
      onWebViewCreated: (controller) {
        _webController = controller;
        controller.addJavaScriptHandler(
          handlerName: 'wiseEpubBridge',
          callback: _onBridgeMessage,
        );
      },
      onLoadStop: (controller, url) {
        if (!_openSent) {
          _sendCommand({'type': 'ping'});
        }
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final url = navigationAction.request.url;
        if (_isAllowedNavigation(url)) {
          return NavigationActionPolicy.ALLOW;
        }
        setState(() => _blockedCount++);
        _record('Blocked external navigation: ${url ?? ''}');
        return NavigationActionPolicy.CANCEL;
      },
      shouldInterceptRequest: (controller, request) async {
        final url = request.url;
        final isMainFrame = request.isForMainFrame ?? false;
        if (_isAllowedResource(url, isMainFrame: isMainFrame)) {
          return null;
        }
        setState(() => _blockedCount++);
        _record('Blocked external request: $url');
        return WebResourceResponse(
          contentType: 'text/plain',
          contentEncoding: 'utf-8',
          data: Uint8List(0),
          statusCode: 403,
          reasonPhrase: 'Forbidden',
          headers: const {'cache-control': 'no-store'},
        );
      },
    );
  }
}

class _SpikeButton extends StatelessWidget {
  const _SpikeButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space8),
          minimumSize: const Size(36, 36),
          textStyle: AppTypography.micro,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
        ),
        child: Text(label),
      ),
    );
  }
}
