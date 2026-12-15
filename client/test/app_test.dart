import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wise/app/app.dart';

void main() {
  testWidgets('starts on the Library section and navigates to Statistics', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: WiseApp()));
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsWidgets);
    expect(find.text('No books yet.'), findsOneWidget);

    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.text('No reading time yet.'), findsOneWidget);
  });

  testWidgets('reaches all four sections from the navigation', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: WiseApp()));
    await tester.pumpAndSettle();

    const sections = <String, String>{
      'Reading': 'Nothing open.',
      'Statistics': 'No reading time yet.',
      'Settings': 'Defaults for now.',
      'Library': 'No books yet.',
    };

    for (final entry in sections.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
    }
  });

  testWidgets('uses a rail on wide surfaces and a bottom bar on narrow ones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: WiseApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
