import 'dart:io';
import 'dart:isolate';

import 'package:epub_core/epub_core.dart';

/// Resolves EPUB spine indexes to the same TOC labels used by the reader.
///
/// The reader engine reports a chapter label for the current TOC entry and
/// inherits it for following sections without their own entry. This resolver
/// mirrors that mapping from the EPUB navigation document so surfaces outside
/// the reader, such as Volume / Details, can show matching chapter names.
class EpubChapterLabelResolver {
  const EpubChapterLabelResolver();

  Future<Map<int, String>> resolve(String filePath) async {
    try {
      return await Isolate.run(() => _readChapterLabels(filePath));
    } catch (_) {
      return const {};
    }
  }
}

Map<int, String> _readChapterLabels(String filePath) {
  final bytes = File(filePath).readAsBytesSync();
  final book = EpubBook.fromBytes(bytes);
  final bySection = <int, String>{};

  void visit(EpubNavItem item) {
    final title = item.title.trim();
    final href = item.href;
    if (title.isNotEmpty && href != null && href.isNotEmpty) {
      final index = book.spineIndexOfHref(href);
      if (index >= 0) {
        // Multiple TOC entries can point at the same content document (for
        // example a part title and its first chapter). The engine resolves
        // the last matching entry for the section.
        bySection[index] = title;
      }
    }
    for (final child in item.children) {
      visit(child);
    }
  }

  for (final item in book.readingNavigation.toc) {
    visit(item);
  }

  final labels = <int, String>{};
  String? inherited;
  for (var index = 0; index < book.spine.length; index++) {
    final own = bySection[index];
    if (own != null) inherited = own;
    if (inherited != null) labels[index] = inherited;
  }
  return labels;
}
