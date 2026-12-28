import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../domain/book_format.dart';
import 'book_file_picker.dart';

/// A source of book files received from outside the app (Android share/open).
abstract interface class IncomingBookSource {
  Stream<List<PickedBookFile>> get files;

  /// Asks the native side for any files waiting to be imported.
  Future<void> refresh();

  void dispose();
}

/// Receives PDF and EPUB files shared to or opened with Wise on Android.
///
/// The Android activity copies content URIs into a private cache directory and
/// exposes them through the `wise/incoming_books` method channel. Files are
/// deleted after their import stream has been consumed.
class IncomingBookService implements IncomingBookSource {
  IncomingBookService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('wise/incoming_books') {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  final MethodChannel _channel;
  final StreamController<List<PickedBookFile>> _files =
      StreamController<List<PickedBookFile>>.broadcast();
  bool _draining = false;
  bool _drainAgain = false;
  bool _disposed = false;

  @override
  Stream<List<PickedBookFile>> get files => _files.stream;

  Future<void> _handleMethodCall(MethodCall call) async {
    if (call.method == 'incomingAvailable') {
      unawaited(_drain());
    }
  }

  @override
  Future<void> refresh() => _drain();

  Future<void> _drain() async {
    if (_disposed) return;
    if (_draining) {
      _drainAgain = true;
      return;
    }
    _draining = true;
    try {
      do {
        _drainAgain = false;
        final List<dynamic>? raw;
        try {
          raw = await _channel.invokeMethod<List<dynamic>>('takePendingFiles');
        } on MissingPluginException {
          return;
        } on PlatformException {
          return;
        }
        if (raw == null || raw.isEmpty) continue;
        final picked = <PickedBookFile>[];
        for (final item in raw) {
          if (item is! Map) continue;
          final path = item['path'];
          final name = item['name'];
          if (path is! String ||
              path.isEmpty ||
              name is! String ||
              name.isEmpty) {
            continue;
          }
          final format = BookFormat.fromFileName(name);
          if (format == null) continue;
          final file = File(path);
          if (!await file.exists()) continue;
          picked.add(
            PickedBookFile(
              displayName: name,
              format: format,
              openRead: () => _openAndDelete(file),
            ),
          );
        }
        if (picked.isNotEmpty && !_files.isClosed) {
          _files.add(picked);
        }
      } while (_drainAgain && !_disposed);
    } catch (_) {
      // The channel is unavailable outside Android and in some tests.
    } finally {
      _draining = false;
    }
  }

  Stream<List<int>> _openAndDelete(File file) async* {
    try {
      yield* file.openRead();
    } finally {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // A leftover cache file is harmless.
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_files.close());
  }
}
