import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../data/epub_document_controller.dart';
import '../../data/webview_epub_engine_bridge.dart';
import '../../domain/highlight.dart';

/// Hosts the loopback EPUB engine page in an [InAppWebView].
class EpubReaderSurface extends StatefulWidget {
  const EpubReaderSurface({
    super.key,
    required this.controller,
    required this.highlights,
    required this.onHighlightTap,
    required this.onCreateHighlight,
    required this.onBack,
  });

  final EpubDocumentController controller;
  final List<Highlight> highlights;
  final ValueChanged<Highlight> onHighlightTap;
  final VoidCallback onCreateHighlight;
  final VoidCallback onBack;

  @override
  State<EpubReaderSurface> createState() => _EpubReaderSurfaceState();
}

class _EpubReaderSurfaceState extends State<EpubReaderSurface> {
  Uri? _pageUri;
  bool _loading = true;
  String? _hostError;
  bool _pageError = false;
  int _reloadToken = 0;

  WebViewEpubEngineBridge? get _bridge {
    final bridge = widget.controller.bridge;
    return bridge is WebViewEpubEngineBridge ? bridge : null;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_startHost());
  }

  Future<void> _startHost() async {
    final bridge = _bridge;
    if (bridge == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hostError = 'The EPUB viewer is not available.';
      });
      return;
    }
    try {
      await bridge.prepareBookUrl();
      if (!mounted) return;
      final pageUri = bridge.pageUri;
      if (pageUri == null) {
        throw StateError('The local EPUB host has no page URL.');
      }
      setState(() {
        _pageUri = pageUri;
        _loading = false;
        _hostError = null;
        _pageError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hostError = 'The local EPUB host could not be started.';
      });
    }
  }

  Future<void> _retryHost() async {
    setState(() {
      _loading = true;
      _hostError = null;
    });
    await _startHost();
  }

  void _retryPage() {
    _bridge?.resetForReload();
    setState(() {
      _pageError = false;
      _reloadToken++;
    });
  }

  bool _isLoopbackOrigin(WebUri? url) {
    final origin = _bridge?.origin;
    if (url == null || origin == null) return false;
    return url.scheme == 'http' &&
        url.host == origin.host &&
        url.port == origin.port;
  }

  bool _isAllowedNavigation(WebUri? url) {
    if (url == null) return false;
    if (_isLoopbackOrigin(url)) return true;
    final origin = _bridge?.origin;
    if (origin == null) return false;
    final text = url.toString();
    if (url.scheme == 'blob') {
      return text.startsWith('blob:${origin.toString()}');
    }
    return url.scheme == 'about' && text == 'about:blank';
  }

  bool _isAllowedResource(WebUri url) {
    if (_isLoopbackOrigin(url)) return true;
    final origin = _bridge?.origin;
    if (origin == null) return false;
    if (url.scheme == 'data' || url.scheme == 'about') return true;
    if (url.scheme == 'blob') {
      return url.toString().startsWith('blob:${origin.toString()}');
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_hostError != null) {
      return _SurfaceMessage(
        key: const ValueKey('epub-view-error'),
        message: _hostError!,
        onRetry: () => unawaited(_retryHost()),
        onBack: widget.onBack,
      );
    }
    if (_pageError) {
      return _SurfaceMessage(
        key: const ValueKey('epub-page-error'),
        message: 'The book page could not be loaded.',
        onRetry: _retryPage,
        onBack: widget.onBack,
      );
    }
    final pageUri = _pageUri;
    if (_loading || pageUri == null) {
      return const Center(
        key: ValueKey('epub-view-loading'),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      );
    }

    return InAppWebView(
      key: ValueKey('epub-webview-$_reloadToken'),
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
        _bridge?.attachWebView(controller);
      },
      onLoadStop: (controller, url) {
        _bridge?.notifyPageLoadStop();
      },
      onReceivedError: (controller, request, error) {
        if ((request.isForMainFrame ?? false) && mounted) {
          setState(() => _pageError = true);
        }
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final url = navigationAction.request.url;
        if (_isAllowedNavigation(url)) {
          return NavigationActionPolicy.ALLOW;
        }
        return NavigationActionPolicy.CANCEL;
      },
      shouldInterceptRequest: (controller, request) async {
        final url = request.url;
        if (_isAllowedResource(url)) return null;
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

class _SurfaceMessage extends StatelessWidget {
  const _SurfaceMessage({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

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
              'EPUB / ERROR',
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
            const SizedBox(height: AppSpacing.space16),
            Wrap(
              spacing: AppSpacing.space8,
              runSpacing: AppSpacing.space8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  key: const ValueKey('epub-surface-back'),
                  onPressed: onBack,
                  child: const Text('Back'),
                ),
                FilledButton(
                  key: const ValueKey('epub-surface-retry'),
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
