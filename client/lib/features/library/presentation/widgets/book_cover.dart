import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../data/library_providers.dart';
import 'fallback_book_cover.dart';

/// Shows a stored cover image, or the deliberate fallback when it is missing.
class BookCover extends ConsumerWidget {
  const BookCover({
    super.key,
    required this.title,
    required this.author,
    this.coverPath,
    this.seed,
  });

  final String title;
  final String? author;

  /// Path relative to the application support directory.
  final String? coverPath;

  /// Stable book identity used to choose the generated fallback variant.
  final String? seed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final path = coverPath?.trim();
    final storage = ref.watch(bookStorageProvider).asData?.value;
    final fallback = FallbackBookCover(
      title: title,
      author: author,
      seed: seed,
    );

    Widget content = fallback;
    if (path != null &&
        path.isNotEmpty &&
        storage != null &&
        storage.resolve(path).existsSync()) {
      content = Image.file(
        storage.resolve(path),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: ClipRect(child: content),
    );
  }
}
