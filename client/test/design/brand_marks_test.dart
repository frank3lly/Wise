import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/brand_marks.dart';
import 'package:wise/design/theme.dart';

void main() {
  testWidgets('WiseMark renders at small and large sizes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Row(
          children: [
            WiseMark(size: 24),
            WiseMark(size: 96),
            WiseStencilMark(size: 24),
            WiseStencilMark(size: 96),
          ],
        ),
      ),
    );
    expect(find.byType(WiseMark), findsNWidgets(2));
    expect(find.byType(WiseStencilMark), findsNWidgets(2));
    expect(find.bySemanticsLabel('Wise mark'), findsNothing);
    expect(tester.getSize(find.byType(WiseMark).first), const Size(24, 24));
    expect(tester.getSize(find.byType(WiseMark).last), const Size(96, 96));
    expect(tester.takeException(), isNull);
  });

  testWidgets('marks can expose optional semantics', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Column(
          children: [
            WiseMark(size: 32, excludeFromSemantics: false),
            WiseStencilMark(size: 32, excludeFromSemantics: false),
          ],
        ),
      ),
    );
    expect(find.bySemanticsLabel('Wise mark'), findsOneWidget);
    expect(find.bySemanticsLabel('Wise stencil mark'), findsOneWidget);
  });

  test(
    'Android icons, adaptive layers and loading screen match the brand sources',
    () async {
      final pairs = <String, String>{
        'android/app/src/main/res/mipmap-mdpi/ic_launcher.png':
            '../design/brand/icons/png/app-icon-48.png',
        'android/app/src/main/res/mipmap-hdpi/ic_launcher.png':
            '../design/brand/icons/png/app-icon-72.png',
        'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png':
            '../design/brand/icons/png/app-icon-96.png',
        'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png':
            '../design/brand/icons/png/app-icon-144.png',
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png':
            '../design/brand/icons/png/app-icon-192.png',
        'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_background.png':
            '../design/brand/icons/png/adaptive-background-432.png',
        'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png':
            '../design/brand/icons/png/adaptive-foreground-432.png',
        'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_monochrome.png':
            '../design/brand/icons/png/monochrome-432.png',
      };
      for (final entry in pairs.entries) {
        expect(
          await File(entry.key).readAsBytes(),
          await File(entry.value).readAsBytes(),
          reason: entry.key,
        );
      }
      final adaptive = await File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
      ).readAsString();
      expect(adaptive, contains('<adaptive-icon'));
      expect(adaptive, contains('<background'));
      expect(adaptive, contains('<foreground'));
      expect(adaptive, contains('<monochrome'));
      final splashMark = await File(
        'android/app/src/main/res/drawable-nodpi/splash_mark.png',
      ).readAsBytes();
      expect(splashMark.length, greaterThan(1000));
      expect(splashMark.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
      expect(
        await File('../design/brand/graphics/splash-android.svg').exists(),
        isTrue,
      );
      expect(
        await File('../design/brand/graphics/splash-windows.svg').exists(),
        isTrue,
      );
      for (final path in [
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
      ]) {
        final xml = await File(path).readAsString();
        expect(xml, contains('@color/splash_background'));
        expect(xml, contains('@drawable/splash_mark'));
      }
      final colors = await File(
        'android/app/src/main/res/values/colors.xml',
      ).readAsString();
      expect(colors, contains('#0A0A0A'));
      final styles = await File('android/app/src/main/res/values/styles.xml')
          .readAsString();
      expect(styles, contains('Theme.Black.NoTitleBar'));
      final v31 = await File(
        'android/app/src/main/res/values-v31/styles.xml',
      ).readAsString();
      expect(v31, contains('windowSplashScreenBrandingImage'));
      expect(
        await File(
          'android/app/src/main/res/drawable-xxhdpi/splash_branding.png',
        ).exists(),
        isTrue,
      );
    },
  );
  test('Windows icon matches the brand source', () async {
    final ico = await File('windows/runner/resources/app_icon.ico')
        .readAsBytes();
    final source = await File('../design/brand/icons/wise.ico').readAsBytes();
    expect(ico, source);
  });
}
