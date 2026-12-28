import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/brand_marks.dart';
import '../design/tokens.dart';
import '../features/library/data/library_providers.dart';

/// How long the loading screen remains visible at minimum on launch.
///
/// Tests may override this to [Duration.zero] or a controlled value.
final splashMinDurationProvider = Provider<Duration>((ref) {
  return const Duration(milliseconds: 1200);
});

const Color _splashBackground = Color(0xFF0A0A0A);
const Color _splashTagline = Color(0xFF8A8A8A);

/// The first screen of the app: the mark with `ONE MORE PAGE.`.
///
/// Android gets the vertical variant; Windows (and desktop) get the
/// horizontal lockup. The native Android launch screen shows the same block.
class WiseSplashScreen extends StatelessWidget {
  const WiseSplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final platform = Theme.of(context).platform;
    final desktopLayout =
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux ||
        platform == TargetPlatform.macOS;

    final content = desktopLayout
        ? _DesktopSplashLayout(
            key: const ValueKey('wise-splash-windows'),
            width: width,
          )
        : _AndroidSplashLayout(
            key: const ValueKey('wise-splash-android'),
            width: width,
          );

    return Material(
      key: const ValueKey('wise-splash'),
      color: _splashBackground,
      child: Semantics(
        container: true,
        label: 'Wise. One more page.',
        child: ExcludeSemantics(
          child: SafeArea(child: Center(child: content)),
        ),
      ),
    );
  }
}

class _AndroidSplashLayout extends StatelessWidget {
  const _AndroidSplashLayout({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final markSize = (width * 0.44).clamp(112.0, 248.0).toDouble();
    final gap = (width * 0.11).clamp(28.0, 64.0).toDouble();
    final wordSize = (width * 0.05).clamp(16.0, 26.0).toDouble();
    final taglineSize = (width * 0.028).clamp(9.5, 14.0).toDouble();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WiseMark(size: markSize),
        SizedBox(height: gap),
        Text(
          'WISE',
          style: TextStyle(
            fontFamily: AppTypography.monoFamily,
            fontFamilyFallback: AppTypography.monoFallback,
            fontSize: wordSize,
            fontWeight: FontWeight.w600,
            letterSpacing: wordSize * 0.24,
            height: 1,
            color: AppColors.paper,
          ),
        ),
        SizedBox(height: taglineSize * 1.8),
        Text(
          'ONE MORE PAGE.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.monoFamily,
            fontFamilyFallback: AppTypography.monoFallback,
            fontSize: taglineSize,
            fontWeight: FontWeight.w400,
            letterSpacing: taglineSize * 0.28,
            height: 1.2,
            color: _splashTagline,
          ),
        ),
      ],
    );
  }
}

class _DesktopSplashLayout extends StatelessWidget {
  const _DesktopSplashLayout({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final markSize = (width * 0.15).clamp(128.0, 220.0).toDouble();
    final wordSize = (width * 0.021).clamp(20.0, 30.0).toDouble();
    final taglineSize = (width * 0.011).clamp(10.5, 15.0).toDouble();

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WiseMark(size: markSize),
          SizedBox(width: math.max(28.0, markSize * 0.22)),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WISE',
                style: TextStyle(
                  fontFamily: AppTypography.monoFamily,
                  fontFamilyFallback: AppTypography.monoFallback,
                  fontSize: wordSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: wordSize * 0.24,
                  height: 1,
                  color: AppColors.paper,
                ),
              ),
              SizedBox(height: taglineSize * 1.6),
              Text(
                'ONE MORE PAGE.',
                style: TextStyle(
                  fontFamily: AppTypography.monoFamily,
                  fontFamilyFallback: AppTypography.monoFallback,
                  fontSize: taglineSize,
                  fontWeight: FontWeight.w400,
                  letterSpacing: taglineSize * 0.28,
                  height: 1.2,
                  color: _splashTagline,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Holds the loading screen until the library and storage are ready and the
/// minimum splash time has elapsed.
class WiseSplashGate extends ConsumerStatefulWidget {
  const WiseSplashGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WiseSplashGate> createState() => _WiseSplashGateState();
}

class _WiseSplashGateState extends ConsumerState<WiseSplashGate> {
  Timer? _timer;
  late bool _minimumElapsed;

  @override
  void initState() {
    super.initState();
    final minimum = ref.read(splashMinDurationProvider);
    _minimumElapsed = minimum <= Duration.zero;
    if (!_minimumElapsed) {
      _timer = Timer(minimum, () {
        if (!mounted) return;
        setState(() => _minimumElapsed = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(bookStorageProvider);
    final books = ref.watch(libraryBooksProvider);
    final ready =
        _minimumElapsed && !storage.isLoading && !books.isLoading;
    if (ready) return widget.child;
    return const WiseSplashScreen();
  }
}
