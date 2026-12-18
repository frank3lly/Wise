import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/reading/data/epub_engine_server.dart';

class _Response {
  _Response(this.statusCode, this.headers, this.body);

  final int statusCode;
  final HttpHeaders headers;
  final Uint8List body;

  String get text => utf8.decode(body);
}

Future<_Response> _request(Uri uri, {String method = 'GET'}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    final response = await request.close();
    final chunks = <int>[];
    await for (final chunk in response) {
      chunks.addAll(chunk);
    }
    return _Response(
      response.statusCode,
      response.headers,
      Uint8List.fromList(chunks),
    );
  } finally {
    client.close(force: true);
  }
}

Future<String> _rawRequest(int port, String requestTarget) async {
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
  try {
    socket.write(
      'GET $requestTarget HTTP/1.1\r\n'
      'Host: 127.0.0.1:$port\r\n'
      'Connection: close\r\n\r\n',
    );
    await socket.flush();
    final bytes = <int>[];
    await for (final chunk in socket) {
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes, allowMalformed: true);
  } finally {
    socket.destroy();
  }
}

void main() {
  late Directory temp;
  late File bookFile;
  late Map<String, Uint8List> assets;
  late List<EpubEngineServer> servers;

  EpubEngineServer makeServer() {
    final server = EpubEngineServer(
      bookFile: bookFile,
      loadAsset: (key) async {
        final bytes = assets[key];
        if (bytes == null) throw StateError('Missing test asset: $key');
        return bytes;
      },
    );
    servers.add(server);
    return server;
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('wise_epub_engine_server_');
    bookFile = File('${temp.path}/reader.epub');
    await bookFile.writeAsBytes(utf8.encode('test-epub-bytes'));
    assets = <String, Uint8List>{
      for (final path in EpubEngineServer.allowedAssetPaths)
        path.substring(1): Uint8List.fromList(utf8.encode('asset:$path')),
      'assets/epub_reader/index.html': Uint8List.fromList(
        utf8.encode(
          '<!doctype html><meta http-equiv="Content-Security-Policy" '
          'content="default-src none"><title>spike</title>',
        ),
      ),
    };
    servers = [];
  });

  tearDown(() async {
    for (final server in servers) {
      await server.close();
    }
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('binds loopback on a random port with a per-server token', () async {
    final first = makeServer();
    final second = makeServer();
    await first.start();
    await second.start();

    expect(first.origin!.host, '127.0.0.1');
    expect(first.origin!.port, greaterThan(0));
    expect(first.pageUri!.host, '127.0.0.1');
    expect(first.pageUri!.scheme, 'http');
    expect(first.pageUri!.path, startsWith('/reader/'));
    expect(first.bookUri!.path, startsWith('/book/'));
    expect(first.pageUri!.path.split('/').last.length, greaterThan(20));
    expect(first.bookUri != second.bookUri, isTrue);
    expect(first.pageUri != second.pageUri, isTrue);
    expect(first.pageUri!.port != second.pageUri!.port, isTrue);
  });

  test('serves the bridge page with the restrictive security policy', () async {
    final server = makeServer();
    await server.start();

    final response = await _request(server.pageUri!);
    expect(response.statusCode, 200);
    expect(response.headers.contentType?.mimeType, 'text/html');
    expect(
      response.headers.value('content-security-policy'),
      EpubEngineServer.contentSecurityPolicy,
    );
    expect(response.headers.value('cache-control'), 'no-store');
    expect(response.headers.value('x-content-type-options'), 'nosniff');
    expect(response.text, contains('Content-Security-Policy'));
    expect(response.text, contains('spike'));
  });

  test(
    'serves allowlisted engine assets with expected content types',
    () async {
      final server = makeServer();
      await server.start();
      final origin = server.origin!;

      Future<void> expectAsset(String path, String mimeType) async {
        final response = await _request(origin.replace(path: path));
        expect(response.statusCode, 200, reason: path);
        expect(response.headers.contentType?.mimeType, mimeType, reason: path);
        expect(response.headers.value('cache-control'), 'no-store');
        expect(response.text, 'asset:$path');
      }

      await expectAsset('/assets/epub_reader/bridge.js', 'text/javascript');
      await expectAsset('/assets/epub_reader/bridge.css', 'text/css');
      await expectAsset(
        '/assets/epub_reader/vendor/foliate/view.js',
        'text/javascript',
      );
      await expectAsset(
        '/assets/epub_reader/vendor/foliate/vendor/zip.js',
        'text/javascript',
      );
      await expectAsset('/assets/fonts/Literata-Regular.ttf', 'font/ttf');
      await expectAsset('/assets/fonts/Literata-Italic.ttf', 'font/ttf');
    },
  );

  test('rejects unknown paths, wrong tokens and non-GET methods', () async {
    final server = makeServer();
    await server.start();
    final origin = server.origin!;

    final unknownAsset = await _request(
      origin.replace(path: '/assets/epub_reader/missing.js'),
    );
    expect(unknownAsset.statusCode, 404);

    final unknownPath = await _request(origin.replace(path: '/secret'));
    expect(unknownPath.statusCode, 404);

    final wrongReader = await _request(origin.replace(path: '/reader/wrong'));
    expect(wrongReader.statusCode, 404);

    final wrongBook = await _request(origin.replace(path: '/book/wrong'));
    expect(wrongBook.statusCode, 404);

    final post = await _request(server.pageUri!, method: 'POST');
    expect(post.statusCode, 405);
  });

  test('serves the single open book with the token path', () async {
    final server = makeServer();
    await server.start();

    final response = await _request(server.bookUri!);
    expect(response.statusCode, 200);
    expect(response.headers.contentType?.mimeType, 'application/epub+zip');
    expect(response.headers.value('cache-control'), 'no-store');
    expect(response.text, 'test-epub-bytes');

    final head = await _request(server.bookUri!, method: 'HEAD');
    expect(head.statusCode, 200);
    expect(head.body, isEmpty);
    expect(head.headers.value(HttpHeaders.contentLengthHeader), '15');
  });

  test('rejects path traversal in asset and book paths', () async {
    final server = makeServer();
    await server.start();
    final port = server.port!;

    for (final target in [
      '/assets/epub_reader/../secret',
      '/assets/epub_reader/%2e%2e/secret',
      '/assets/epub_reader/..%2fsecret',
      '/book/../secret',
      '/reader/..%2fsecret',
      '/assets/epub_reader%5c..%5csecret',
    ]) {
      final raw = await _rawRequest(port, target);
      final statusLine = raw.split('\r\n').first;
      expect(
        statusLine.contains(' 403 ') || statusLine.contains(' 404 '),
        isTrue,
        reason: '$target returned $statusLine',
      );
      expect(statusLine.contains(' 200 '), isFalse, reason: target);
    }
  });

  test('close is idempotent and stops accepting connections', () async {
    final server = makeServer();
    await server.start();
    final oldPort = server.port!;
    expect(server.isClosed, isFalse);

    await server.close();
    await server.close();
    expect(server.isClosed, isTrue);
    expect(server.pageUri, isNull);
    expect(server.bookUri, isNull);

    await expectLater(
      _request(
        Uri.parse('http://127.0.0.1:$oldPort/assets/epub_reader/bridge.js'),
      ),
      throwsA(anyOf(isA<SocketException>(), isA<HttpException>())),
    );
  });

  test('maps asset extensions to content types', () {
    expect(
      EpubEngineServer.contentTypeForPath('index.html'),
      startsWith('text/html'),
    );
    expect(
      EpubEngineServer.contentTypeForPath('bridge.js'),
      startsWith('text/javascript'),
    );
    expect(
      EpubEngineServer.contentTypeForPath('bridge.css'),
      startsWith('text/css'),
    );
    expect(EpubEngineServer.contentTypeForPath('font.ttf'), 'font/ttf');
    expect(
      EpubEngineServer.contentTypeForPath('book.epub'),
      'application/epub+zip',
    );
    expect(EpubEngineServer.contentTypeForPath('cover.png'), 'image/png');
    expect(EpubEngineServer.contentTypeForPath('cover.jpg'), 'image/jpeg');
    expect(EpubEngineServer.contentTypeForPath('image.svg'), 'image/svg+xml');
    expect(
      EpubEngineServer.contentTypeForPath('unknown.bin'),
      'application/octet-stream',
    );
  });
}
