import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Loads a bundled Flutter asset by its asset key.
typedef EpubEngineAssetLoader = Future<Uint8List> Function(String assetKey);

/// A loopback HTTP server scoped to the spike engine assets and one EPUB book.
///
/// The server binds to `127.0.0.1` on a random port, serves a fixed allowlist
/// of engine assets and exposes the open book only under a random token path.
class EpubEngineServer {
  EpubEngineServer({
    required this.bookFile,
    required this.loadAsset,
    Random? random,
  }) : _random = random ?? Random.secure();

  /// Content security policy applied to the bridge page and its assets.
  static const String contentSecurityPolicy =
      "default-src 'none'; script-src 'self'; "
      "style-src 'self' 'unsafe-inline' blob:; "
      "img-src 'self' data: blob:; font-src 'self' data: blob:; "
      "connect-src 'self'; frame-src 'self' blob:; media-src 'none'; "
      "object-src 'none'; worker-src 'none'; base-uri 'none'; "
      "form-action 'none'; frame-ancestors 'none'";

  /// The only engine assets this server is allowed to serve.
  static const String assetPrefix = '/assets/';

  static const Set<String> allowedAssetPaths = {
    '/assets/epub_reader/index.html',
    '/assets/epub_reader/bridge.js',
    '/assets/epub_reader/bridge.css',
    '/assets/epub_reader/vendor/foliate/view.js',
    '/assets/epub_reader/vendor/foliate/epub.js',
    '/assets/epub_reader/vendor/foliate/epubcfi.js',
    '/assets/epub_reader/vendor/foliate/paginator.js',
    '/assets/epub_reader/vendor/foliate/progress.js',
    '/assets/epub_reader/vendor/foliate/overlayer.js',
    '/assets/epub_reader/vendor/foliate/search.js',
    '/assets/epub_reader/vendor/foliate/text-walker.js',
    '/assets/epub_reader/vendor/foliate/fixed-layout.js',
    '/assets/epub_reader/vendor/foliate/vendor/zip.js',
    '/assets/fonts/Literata-Regular.ttf',
    '/assets/fonts/Literata-Italic.ttf',
  };

  static const Map<String, String> _contentTypes = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'text/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.json': 'application/json; charset=utf-8',
    '.ttf': 'font/ttf',
    '.otf': 'font/otf',
    '.woff': 'font/woff',
    '.woff2': 'font/woff2',
    '.epub': 'application/epub+zip',
    '.png': 'image/png',
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.webp': 'image/webp',
    '.svg': 'image/svg+xml',
  };

  static String contentTypeForPath(String path) {
    final lower = path.toLowerCase();
    for (final entry in _contentTypes.entries) {
      if (lower.endsWith(entry.key)) return entry.value;
    }
    return 'application/octet-stream';
  }

  final File bookFile;
  final EpubEngineAssetLoader loadAsset;
  final Random _random;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  String? _token;
  bool _closed = false;

  bool get isClosed => _closed;

  int? get port => _server?.port;

  /// The loopback bridge page URL for the current open book.
  Uri? get pageUri {
    final server = _server;
    final token = _token;
    if (server == null || token == null) return null;
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/reader/$token',
    );
  }

  /// The loopback URL of the single open book, valid while the server runs.
  Uri? get bookUri {
    final server = _server;
    final token = _token;
    if (server == null || token == null) return null;
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/book/$token',
    );
  }

  Uri? get origin {
    final server = _server;
    if (server == null) return null;
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
    );
  }

  Future<void> start() async {
    if (_closed) {
      throw StateError('The EPUB engine server has already been closed.');
    }
    if (_server != null) {
      throw StateError('The EPUB engine server is already running.');
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _token = _generateToken();
    _server = server;
    _subscription = server.listen(_handleRequest, onError: (_) {});
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final subscription = _subscription;
    final server = _server;
    _subscription = null;
    _server = null;
    _token = null;
    await subscription?.cancel();
    await server?.close(force: true);
  }

  String _generateToken() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (_closed) {
        await _respondStatus(request, HttpStatus.serviceUnavailable);
        return;
      }
      if (request.method != 'GET' && request.method != 'HEAD') {
        await _respondStatus(request, HttpStatus.methodNotAllowed);
        return;
      }
      final rawPath = request.uri.path;
      if (_hasTraversal(rawPath)) {
        await _respondStatus(request, HttpStatus.forbidden);
        return;
      }
      final token = _token;
      if (token == null) {
        await _respondStatus(request, HttpStatus.notFound);
        return;
      }
      if (rawPath == '/reader/$token') {
        await _serveHtml(request);
        return;
      }
      if (rawPath == '/book/$token') {
        await _serveBook(request);
        return;
      }
      if (rawPath.startsWith(assetPrefix)) {
        if (!allowedAssetPaths.contains(rawPath)) {
          await _respondStatus(request, HttpStatus.notFound);
          return;
        }
        await _serveAsset(request, rawPath);
        return;
      }
      await _respondStatus(request, HttpStatus.notFound);
    } catch (_) {
      try {
        await _respondStatus(request, HttpStatus.internalServerError);
      } catch (_) {
        // The connection may already be closed; nothing else to clean up.
      }
    }
  }

  bool _hasTraversal(String rawPath) {
    if (rawPath.contains('\\') ||
        rawPath.contains('\x00') ||
        rawPath.contains('..') ||
        rawPath.contains('//')) {
      return true;
    }
    final lower = rawPath.toLowerCase();
    if (lower.contains('%2e') ||
        lower.contains('%2f') ||
        lower.contains('%5c') ||
        lower.contains('%00')) {
      return true;
    }
    try {
      final decoded = Uri.decodeComponent(rawPath);
      if (decoded.contains('..') ||
          decoded.contains('\\') ||
          decoded.contains('\x00')) {
        return true;
      }
    } catch (_) {
      return true;
    }
    return false;
  }

  Future<void> _serveHtml(HttpRequest request) async {
    final Uint8List bytes;
    try {
      bytes = await loadAsset('assets/epub_reader/index.html');
    } catch (_) {
      await _respondStatus(request, HttpStatus.notFound);
      return;
    }
    _setCommonHeaders(
      request.response,
      contentType: 'text/html; charset=utf-8',
      contentLength: bytes.length,
    );
    request.response.headers.set(
      'content-security-policy',
      contentSecurityPolicy,
    );
    if (request.method == 'HEAD') {
      await request.response.close();
      return;
    }
    request.response.add(bytes);
    await request.response.close();
  }

  Future<void> _serveAsset(HttpRequest request, String path) async {
    final Uint8List bytes;
    try {
      bytes = await loadAsset(path.substring(1));
    } catch (_) {
      await _respondStatus(request, HttpStatus.notFound);
      return;
    }
    _setCommonHeaders(
      request.response,
      contentType: contentTypeForPath(path),
      contentLength: bytes.length,
    );
    if (request.method == 'HEAD') {
      await request.response.close();
      return;
    }
    request.response.add(bytes);
    await request.response.close();
  }

  Future<void> _serveBook(HttpRequest request) async {
    if (!bookFile.existsSync()) {
      await _respondStatus(request, HttpStatus.notFound);
      return;
    }
    final length = bookFile.lengthSync();
    _setCommonHeaders(
      request.response,
      contentType: 'application/epub+zip',
      contentLength: length,
    );
    request.response.headers.set('content-disposition', 'inline');
    if (request.method == 'HEAD') {
      await request.response.close();
      return;
    }
    await request.response.addStream(bookFile.openRead());
    await request.response.close();
  }

  void _setCommonHeaders(
    HttpResponse response, {
    required String contentType,
    required int contentLength,
  }) {
    response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    response.headers.set(HttpHeaders.contentLengthHeader, contentLength);
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('x-content-type-options', 'nosniff');
    response.headers.set('referrer-policy', 'no-referrer');
  }

  Future<void> _respondStatus(HttpRequest request, int status) async {
    final response = request.response;
    response.statusCode = status;
    response.headers.set(
      HttpHeaders.contentTypeHeader,
      'text/plain; charset=utf-8',
    );
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('x-content-type-options', 'nosniff');
    if (request.method != 'HEAD') {
      response.write(
        status == HttpStatus.forbidden
            ? 'Forbidden'
            : status == HttpStatus.notFound
            ? 'Not found'
            : status == HttpStatus.methodNotAllowed
            ? 'Method not allowed'
            : 'Error',
      );
    }
    await response.close();
  }
}
