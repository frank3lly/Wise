import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/sisyphus_motifs.dart';
import 'package:wise/design/tokens.dart';

void main() {
  testWidgets('BoulderTagline exposes the real readable word string', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BoulderTagline(style: TextStyle(fontSize: 10)),
              BoulderTagline(style: TextStyle(fontSize: 24), uppercase: true),
            ],
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('One more page.'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('SlopeProgressBar clamps values and exposes progress semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Column(
          children: [
            SizedBox(
              width: 200,
              child: SlopeProgressBar(progress: 0.34, height: 24),
            ),
            SizedBox(
              width: 200,
              child: SlopeProgressBar(progress: 2.5, height: 24),
            ),
            SizedBox(
              width: 200,
              child: SlopeProgressBar(progress: -4, height: 24),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('34%'), findsOneWidget);
    expect(find.bySemanticsLabel('100%'), findsOneWidget);
    expect(find.bySemanticsLabel('0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('SlopeProgressBar skips animation with disableAnimations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: SizedBox(
            width: 200,
            child: SlopeProgressBar(progress: 0.75, height: 24),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('SlopePatternBackdrop and SlopeRule render without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const SizedBox(
          width: 320,
          height: 200,
          child: Stack(
            children: [
              Positioned.fill(child: SlopePatternBackdrop()),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: SlopeRule(height: 18),
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(AppMotion.normal, const Duration(milliseconds: 180));
    expect(AppMotion.curve, const Cubic(0.2, 0.7, 0.3, 1));
  });
}
