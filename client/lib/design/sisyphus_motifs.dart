import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A text run whose single target letter is replaced by a small boulder.
///
/// The full real string is always exposed to semantics.
class BoulderText extends StatelessWidget {
  const BoulderText({
    super.key,
    required this.text,
    this.targetIndex,
    this.style,
    this.uppercase = false,
    this.restingSlope = true,
  });

  final String text;
  final int? targetIndex;
  final TextStyle? style;
  final bool uppercase;
  final bool restingSlope;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    final resolvedStyle =
        style ?? AppTypography.meta.copyWith(color: foreground);
    final display = uppercase ? text.toUpperCase() : text;
    final index = targetIndex ?? _defaultBoulderIndex(display);
    if (index < 0 || index >= display.length) {
      return Text(display, style: resolvedStyle);
    }
    final before = display.substring(0, index);
    final after = display.substring(index + 1);
    final fontSize = resolvedStyle.fontSize ?? 14;
    final glyphSize = fontSize * 0.86;

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (before.isNotEmpty) Text(before, style: resolvedStyle),
              SizedBox(
                width: glyphSize,
                height: glyphSize,
                child: CustomPaint(
                  painter: _BoulderGlyphPainter(
                    color: resolvedStyle.color ?? foreground,
                    slopeColor: (resolvedStyle.color ?? foreground).withValues(
                      alpha: 0.55,
                    ),
                    restingSlope: restingSlope,
                  ),
                ),
              ),
              if (after.isNotEmpty) Text(after, style: resolvedStyle),
            ],
          ),
        ),
      ),
    );
  }

  int _defaultBoulderIndex(String value) {
    final words = value.split(' ');
    var offset = 0;
    for (final word in words) {
      if (word.toLowerCase().contains('more')) {
        final lower = word.toLowerCase();
        final local = lower.indexOf('o');
        if (local >= 0) return offset + local;
      }
      offset += word.length + 1;
    }
    final lower = value.toLowerCase();
    final fallback = lower.indexOf('o');
    if (fallback >= 0) return fallback;
    return value.isEmpty ? -1 : value.length ~/ 2;
  }
}

/// The restrained `One more page.` tagline with a boulder standing in for `o`.
class BoulderTagline extends StatelessWidget {
  const BoulderTagline({
    super.key,
    this.text = 'One more page.',
    this.style,
    this.uppercase = false,
  });

  final String text;
  final TextStyle? style;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    return BoulderText(text: text, style: style, uppercase: uppercase);
  }
}

class _BoulderGlyphPainter extends CustomPainter {
  const _BoulderGlyphPainter({
    required this.color,
    required this.slopeColor,
    required this.restingSlope,
  });

  final Color color;
  final Color slopeColor;
  final bool restingSlope;

  @override
  void paint(Canvas canvas, Size size) {
    final stoneWidth = size.width * 0.76;
    final stoneHeight = size.height * 0.72;
    final center = Offset(size.width / 2, size.height * 0.42);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: stoneWidth, height: stoneHeight),
      Paint()..color = color,
    );
    if (restingSlope) {
      final y = size.height * 0.92;
      canvas.drawLine(
        Offset(size.width * 0.08, y),
        Offset(size.width * 0.92, y - size.height * 0.08),
        Paint()
          ..color = slopeColor
          ..strokeWidth = math.max(0.8, size.height * 0.06),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BoulderGlyphPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.slopeColor != slopeColor ||
        oldDelegate.restingSlope != restingSlope;
  }
}

/// A quiet 9/16 diagonal hairline for header or footer accents.
class SlopeRule extends StatelessWidget {
  const SlopeRule({super.key, this.height = 18, this.color, this.width});

  final double height;
  final double? width;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = color ?? theme.colorScheme.outline;
    return ExcludeSemantics(
      child: SizedBox(
        width: width ?? double.infinity,
        height: height,
        child: CustomPaint(painter: _SlopeRulePainter(line)),
      ),
    );
  }
}

class _SlopeRulePainter extends CustomPainter {
  const _SlopeRulePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = AppBorders.width;
    final dx = math.min(size.width, size.height * 16 / 9);
    final dy = dx * 9 / 16;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(dx, size.height - dy),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SlopeRulePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// A low-contrast repeating slope pattern for empty states and cards.
class SlopePatternBackdrop extends StatelessWidget {
  const SlopePatternBackdrop({super.key, this.opacity = 0.35});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).colorScheme.outline;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _SlopePatternPainter(line),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SlopePatternPainter extends CustomPainter {
  const _SlopePatternPainter(this.lineColor);

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.35)
      ..strokeWidth = AppBorders.width;
    const step = 120.0;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width + step; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
      final dot = Offset(x + step * 0.65, size.height - step * 0.62);
      if (dot.dx > -10 && dot.dy > -10) {
        canvas.drawCircle(
          dot,
          9,
          Paint()
            ..color = AppColors.stone.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = AppBorders.width,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SlopePatternPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

/// A sloped reading-progress line with a boulder resting at the percentage.
class SlopeProgressBar extends StatelessWidget {
  const SlopeProgressBar({super.key, required this.progress, this.height = 24});

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final clamped = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final percentLabel = '${(clamped * 100).round()}%';
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: percentLabel,
      value: percentLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: clamped),
            duration: reduceMotion ? Duration.zero : AppMotion.normal,
            curve: AppMotion.curve,
            builder: (context, value, child) {
              return CustomPaint(
                painter: _SlopeProgressPainter(
                  progress: value,
                  foreground: foreground,
                  track: outline,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SlopeProgressPainter extends CustomPainter {
  const _SlopeProgressPainter({
    required this.progress,
    required this.foreground,
    required this.track,
  });

  final double progress;
  final Color foreground;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const padding = 5.0;
    final start = Offset(padding, size.height - padding);
    final end = Offset(size.width - padding, padding);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = track
        ..strokeWidth = AppBorders.width,
    );
    final clamped = progress.clamp(0.0, 1.0);
    final current = Offset.lerp(start, end, clamped)!;
    canvas.drawLine(
      start,
      current,
      Paint()
        ..color = foreground
        ..strokeWidth = 1.6,
    );
    canvas.drawOval(
      Rect.fromCenter(center: current, width: 10, height: 9),
      Paint()..color = foreground,
    );
  }

  @override
  bool shouldRepaint(covariant _SlopeProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.foreground != foreground ||
        oldDelegate.track != track;
  }
}
