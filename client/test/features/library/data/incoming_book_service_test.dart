import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/library/data/book_file_picker.dart';
import 'package:wise/features/library/data/incoming_book_service.dart';
import 'package:wise/features/library/domain/book_format.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('wise/test_incoming_books');

  test(
    'drains native files, exposes picked files and deletes cache copies',
    () async {
      final directory = await Directory.systemTemp.createTemp('wise_incoming_');
      addTearDown(() async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final file = File('${directory.path}/copy.pdf');
      await file.writeAsBytes([1, 2, 3]);
      var pending = <Map<String, String>>[
        {'path': file.path, 'name': 'Shared Book.pdf'},
        {'path': '${directory.path}/missing.epub', 'name': 'Missing.epub'},
      ];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'takePendingFiles') {
              final current = pending;
              pending = [];
              return current;
            }
            return null;
          });

      final service = IncomingBookService(channel: channel);
      addTearDown(service.dispose);
      final first = Completer<List<PickedBookFile>>();
      final subscription = service.files.listen(first.complete);
      addTearDown(subscription.cancel);

      await service.refresh();
      final picked = await first.future;

      expect(picked, hasLength(1));
      expect(picked.single.displayName, 'Shared Book.pdf');
      expect(picked.single.format, BookFormat.pdf);
      final bytes = await picked.single
          .openRead()
          .expand((chunk) => chunk)
          .toList();
      expect(bytes, [1, 2, 3]);
      expect(await file.exists(), isFalse);
    },
  );

  test(
    'refreshes again when the native side signals an incoming file',
    () async {
      final directory = await Directory.systemTemp.createTemp('wise_incoming_');
      addTearDown(() async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final file = File('${directory.path}/shared.epub');
      await file.writeAsBytes([4, 5]);
      var delivered = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'takePendingFiles') {
              if (delivered) return <Map<String, String>>[];
              delivered = true;
              return <Map<String, String>>[
                {'path': file.path, 'name': 'Shared.epub'},
              ];
            }
            return null;
          });

      final service = IncomingBookService(channel: channel);
      addTearDown(service.dispose);
      final received = Completer<List<PickedBookFile>>();
      final subscription = service.files.listen(received.complete);
      addTearDown(subscription.cancel);

      const codec = StandardMethodCodec();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            codec.encodeMethodCall(const MethodCall('incomingAvailable')),
            (_) {},
          );
      final picked = await received.future;
      expect(picked.single.displayName, 'Shared.epub');
      expect(picked.single.format, BookFormat.epub);
    },
  );
}
