import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'epub_engine_bridge.dart';
import 'epub_engine_server.dart';

Future<Uint8List> _loadBundledAsset(String key) async {
  final data = await rootBundle.load(key);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

class _PendingCommand {
  _PendingCommand(this.command);

  final Map<String, Object?> command;
  final Completer<void> completer = Completer<void>();
}

/// [EpubEngineBridge] backed by an [InAppWebView] and the local loopback host.
class WebViewEpubEngineBridge implements EpubEngineBridge, EpubBookUrlProvider {
  WebViewEpubEngineBridge({
    required String filePath,
    EpubEngineAssetLoader? loadAsset,
  }) : server = EpubEngineServer(
         bookFile: File(filePath),
         loadAsset: loadAsset ?? _loadBundledAsset,
       );

  final EpubEngineServer server;

  final StreamController<EpubEngineEvent> _events =
      StreamController<EpubEngineEvent>.broadcast();
  final List<_PendingCommand> _pendingCommands = [];

  InAppWebViewController? _webController;
  Future<Uri>? _preparing;
  String? _lastOpenBookUrl;
  int? _lastOpenPageCount;
  bool _pageReady = false;
  bool _handlerAttached = false;
  bool _disposed = false;
  bool _flushing = false;

  @override
  Stream<EpubEngineEvent> get events => _events.stream;

  Uri? get pageUri => server.pageUri;

  Uri? get origin => server.origin;

  @override
  Future<Uri> prepareBookUrl() {
    if (_disposed) {
      return Future<Uri>.error(StateError('The EPUB bridge is closed.'));
    }
    final existing = _preparing;
    if (existing != null) return existing;
    final future = () async {
      await server.start();
      final bookUri = server.bookUri;
      if (bookUri == null) {
        throw StateError('The loopback EPUB host has no book URL.');
      }
      return bookUri;
    }();
    _preparing = future.catchError((Object error) {
      _preparing = null;
      _emitEvent(
        const EpubEngineError(
          command: 'open',
          message: 'The local EPUB host could not start.',
        ),
      );
      throw error;
    });
    return _preparing!;
  }

  /// Attaches the WebView controller created by the reader surface.
  void attachWebView(InAppWebViewController controller) {
    if (_disposed) return;
    if (_handlerAttached) {
      try {
        _webController?.removeJavaScriptHandler(
          handlerName: EpubBridgeProtocol.handlerName,
        );
      } catch (_) {
        // The old WebView may already be disposed.
      }
    }
    _webController = controller;
    controller.addJavaScriptHandler(
      handlerName: EpubBridgeProtocol.handlerName,
      callback: _handleJsMessage,
    );
    _handlerAttached = true;
  }

  /// Called by the surface when the bridge page finishes loading.
  void notifyPageLoadStop() {
    if (_disposed || _pageReady || _webController == null) return;
    final script = EpubBridgeProtocol.commandScript({'type': 'ping'});
    unawaited(
      _webController!.evaluateJavascript(source: script).catchError((_) {}),
    );
  }

  /// Resets readiness before the surface retries a failed page load.
  void resetForReload() {
    if (_disposed) return;
    _pageReady = false;
    _pendingCommands.removeWhere((entry) => entry.command['type'] == 'open');
    final url = _lastOpenBookUrl;
    if (url != null) {
      _pendingCommands.insert(
        0,
        _PendingCommand(<String, Object?>{
          'type': 'open',
          'bookUrl': url,
          if (_lastOpenPageCount != null) 'pageCount': _lastOpenPageCount,
        }),
      );
    }
  }

  void _handleJsMessage(List<dynamic> arguments) {
    if (_disposed || arguments.isEmpty) return;
    final raw = arguments.first;
    try {
      if (EpubBridgeProtocol.isPageReady(raw)) {
        _pageReady = true;
        unawaited(_flushPending());
        return;
      }
      final event = EpubBridgeProtocol.tryDecodeEvent(raw);
      if (event != null) {
        _emitEvent(event);
      }
    } catch (_) {
      // Malformed bridge payloads are ignored without crashing the reader.
    }
  }

  void _emitEvent(EpubEngineEvent event) {
    if (_disposed || _events.isClosed) return;
    _events.add(event);
  }

  Future<void> _sendCommand(Map<String, Object?> command) {
    if (_disposed) return Future.value();
    if (_webController == null || !_pageReady) {
      final pending = _PendingCommand(command);
      _pendingCommands.add(pending);
      return pending.completer.future;
    }
    return _evaluateCommand(command);
  }

  Future<void> _evaluateCommand(Map<String, Object?> command) async {
    final controller = _webController;
    if (_disposed || controller == null) return;
    final script = EpubBridgeProtocol.commandScript(command);
    try {
      await controller.evaluateJavascript(source: script);
    } catch (_) {
      _emitEvent(
        EpubEngineError(
          command: command['type']?.toString(),
          message: 'The EPUB engine command could not be sent.',
        ),
      );
    }
  }

  Future<void> _flushPending() async {
    if (_flushing || _disposed) return;
    _flushing = true;
    try {
      while (_pendingCommands.isNotEmpty && _pageReady && !_disposed) {
        final pending = _pendingCommands.removeAt(0);
        await _evaluateCommand(pending.command);
        if (!pending.completer.isCompleted) pending.completer.complete();
      }
    } finally {
      _flushing = false;
    }
  }

  @override
  Future<void> openBook(String bookUrl, {int? pageCount}) {
    _lastOpenBookUrl = bookUrl;
    _lastOpenPageCount = pageCount != null && pageCount >= 1 ? pageCount : null;
    return _sendCommand({
      'type': 'open',
      'bookUrl': bookUrl,
      if (_lastOpenPageCount != null) 'pageCount': _lastOpenPageCount,
    });
  }

  @override
  Future<void> goTo(String target) {
    return _sendCommand({'type': 'goTo', 'target': target});
  }

  @override
  Future<void> nextPage() {
    return _sendCommand({'type': 'next'});
  }

  @override
  Future<void> previousPage() {
    return _sendCommand({'type': 'previous'});
  }

  @override
  Future<void> goToFraction(double fraction) {
    if (!fraction.isFinite) return Future.value();
    final clamped = fraction.clamp(0.0, 1.0);
    return _sendCommand({'type': 'goToFraction', 'fraction': clamped});
  }

  @override
  Future<void> requestToc() {
    return _sendCommand({'type': 'getToc'});
  }

  @override
  Future<void> applyStyle(EpubReaderStyle style) {
    return _sendCommand(style.toCommand());
  }

  @override
  Future<void> search(String query) {
    return _sendCommand({'type': 'search', 'query': query});
  }

  @override
  Future<void> clearSearch() {
    return _sendCommand({'type': 'clearSearch'});
  }

  @override
  Future<void> goToSearchResult(String cfi) {
    return _sendCommand({'type': 'goToSearchResult', 'cfi': cfi});
  }

  @override
  Future<void> setAnnotations(List<EpubHighlightAnnotation> annotations) {
    return _sendCommand({
      'type': 'setAnnotations',
      'annotations': [
        for (final annotation in annotations) annotation.toJson(),
      ],
    });
  }

  @override
  Future<void> deselect() {
    return _sendCommand({'type': 'deselect'});
  }

  @override
  Future<void> adjustSelection(
    String handle,
    double x,
    double y, {
    bool allowPageTurn = true,
  }) {
    if (!x.isFinite || !y.isFinite) return Future.value();
    return _sendCommand({
      'type': 'adjustSelection',
      'handle': handle,
      'x': x,
      'y': y,
      'allowPageTurn': allowPageTurn,
    });
  }

  @override
  Future<void> resolveChapterLabels(
    List<String> cfis, {
    required int requestId,
  }) {
    return _sendCommand({
      'type': 'resolveChapterLabels',
      'requestId': requestId,
      'targets': cfis,
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pageReady = false;
    for (final pending in _pendingCommands) {
      if (!pending.completer.isCompleted) pending.completer.complete();
    }
    _pendingCommands.clear();
    if (_handlerAttached) {
      try {
        _webController?.removeJavaScriptHandler(
          handlerName: EpubBridgeProtocol.handlerName,
        );
      } catch (_) {
        // The WebView may already be gone.
      }
    }
    _webController = null;
    _handlerAttached = false;
    unawaited(server.close());
    if (!_events.isClosed) unawaited(_events.close());
  }
}
