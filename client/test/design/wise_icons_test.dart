import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/design/wise_icons.dart';

void main() {
  testWidgets('every custom icon paints from its SVG geometry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Wrap(
            children: [
              for (final icon in WiseIcons.values)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    WiseIcon(icon, size: 24),
                    WiseIcon(icon, size: 48),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(WiseIcon), findsNWidgets(WiseIcons.values.length * 2));
  });

  testWidgets('WiseIcon exposes an optional semantic label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: WiseIcon(
            WiseIcons.library,
            size: 20,
            semanticLabel: 'Library',
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Library'), findsOneWidget);
  });

  testWidgets('WiseIcon follows IconTheme colour and size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Center(
          child: IconTheme(
            data: IconThemeData(color: Color(0xFF123456), size: 30),
            child: WiseIcon(WiseIcons.search),
          ),
        ),
      ),
    );

    final icon = tester.widget<WiseIcon>(find.byType(WiseIcon));
    expect(icon.icon, WiseIcons.search);
    expect(icon.size, isNull);
    final paint = find.descendant(
      of: find.byType(WiseIcon),
      matching: find.byType(CustomPaint),
    );
    expect(tester.getSize(paint), const Size(30, 30));
  });
}
