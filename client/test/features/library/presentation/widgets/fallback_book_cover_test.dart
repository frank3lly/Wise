import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/tokens.dart';
import 'package:wise/features/library/presentation/widgets/fallback_book_cover.dart';

void main() {
  test('variant selection is deterministic and varied', () {
    expect(
      fallbackCoverVariantFor('book-a'),
      fallbackCoverVariantFor('book-a'),
    );
    final variants = {
      for (var i = 0; i < 40; i++) fallbackCoverVariantFor('book-$i'),
    };
    expect(variants.length, greaterThan(3));
    expect(FallbackCoverVariant.paper.isLight, isTrue);
    expect(FallbackCoverVariant.indexCard.isLight, isTrue);
    expect(FallbackCoverVariant.moon.isLight, isFalse);
  });

  testWidgets('light and dark fallback variants stay readable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Row(
          children: [
            SizedBox(
              width: 120,
              height: 180,
              child: FallbackBookCover(
                title: 'Paper Book',
                author: 'Ada Lovelace',
                variant: FallbackCoverVariant.paper,
              ),
            ),
            SizedBox(
              width: 120,
              height: 180,
              child: FallbackBookCover(
                title: 'Dark Book',
                author: 'Grace Hopper',
                variant: FallbackCoverVariant.moon,
              ),
            ),
          ],
        ),
      ),
    );
    final paperTitle = tester.widget<Text>(find.text('Paper Book'));
    final darkTitle = tester.widget<Text>(find.text('Dark Book'));
    expect(paperTitle.style?.color, AppColors.ink);
    expect(darkTitle.style?.color, AppColors.paper);
    expect(tester.takeException(), isNull);
  });
}
