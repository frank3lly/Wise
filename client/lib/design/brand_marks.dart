import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const Color _markStone = Color(0xFF4C4C4C);
const Color _markMoon = Color(0xFFD1D1D1);
const Color _markInk = Color(0xFF050505);

Path _readerPath() {
  return Path()
    ..moveTo(334, 185)
    ..lineTo(325, 193)
    ..lineTo(325, 203)
    ..lineTo(322, 211)
    ..lineTo(322, 217)
    ..lineTo(314, 232)
    ..lineTo(315, 235)
    ..lineTo(317, 235)
    ..lineTo(316, 231)
    ..lineTo(319, 226)
    ..lineTo(329, 216)
    ..lineTo(334, 216)
    ..lineTo(333, 227)
    ..lineTo(336, 226)
    ..lineTo(335, 221)
    ..lineTo(337, 211)
    ..lineTo(331, 209)
    ..lineTo(330, 205)
    ..lineTo(338, 205)
    ..lineTo(342, 203)
    ..lineTo(343, 199)
    ..lineTo(340, 201)
    ..lineTo(336, 201)
    ..lineTo(334, 199)
    ..lineTo(337, 196)
    ..lineTo(336, 192)
    ..lineTo(331, 191)
    ..close();
}

/// The primary Sisyphus mark from `design/brand/marks/mark-primary.svg`.
class WiseMark extends StatelessWidget {
  const WiseMark({super.key, this.size = 40, this.excludeFromSemantics = true});

  final double size;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    final visual = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: const _WiseMarkPainter()),
    );
    if (excludeFromSemantics) {
      return ExcludeSemantics(child: visual);
    }
    return Semantics(label: 'Wise mark', image: true, child: visual);
  }
}

class _WiseMarkPainter extends CustomPainter {
  const _WiseMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    final scale = side / 120;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(scale);
    canvas.translate(-290, -110);

    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 736, 414),
      Paint()..color = _markStone,
    );
    canvas.drawCircle(const Offset(348, 189), 91, Paint()..color = _markMoon);
    final slope = Path()
      ..moveTo(0, 414)
      ..lineTo(736, 0)
      ..lineTo(736, 414)
      ..close();
    canvas.drawPath(slope, Paint()..color = _markInk);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(366, 172), width: 70, height: 68),
      Paint()..color = _markInk,
    );
    canvas.drawPath(_readerPath(), Paint()..color = _markInk);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WiseMarkPainter oldDelegate) => false;
}

/// The one-colour stencil mark from `design/brand/marks/mark-stencil-*.svg`.
class WiseStencilMark extends StatelessWidget {
  const WiseStencilMark({
    super.key,
    this.size = 56,
    this.color,
    this.excludeFromSemantics = true,
  });

  final double size;
  final Color? color;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? Theme.of(context).colorScheme.onSurface;
    final visual = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _WiseStencilPainter(resolved)),
    );
    if (excludeFromSemantics) {
      return ExcludeSemantics(child: visual);
    }
    return Semantics(label: 'Wise stencil mark', image: true, child: visual);
  }
}

class _WiseStencilPainter extends CustomPainter {
  const _WiseStencilPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    final scale = side / 200;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(scale);
    canvas.translate(-250, -90);

    final moon = Path()
      ..addOval(Rect.fromCircle(center: const Offset(348, 189), radius: 91));
    final aboveSlope = Path()
      ..moveTo(0, 0)
      ..lineTo(736, 0)
      ..lineTo(0, 414)
      ..close();
    var mark = Path.combine(PathOperation.intersect, moon, aboveSlope);
    final stone = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(366, 172), width: 70, height: 68),
      );
    mark = Path.combine(PathOperation.difference, mark, stone);
    mark = Path.combine(PathOperation.difference, mark, _readerPath());
    canvas.drawPath(mark, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WiseStencilPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Compact wordmark lockup used by the shell and About panels.
class WiseWordmark extends StatelessWidget {
  const WiseWordmark({
    super.key,
    this.tagline = const SizedBox.shrink(),
    this.nameStyle,
  });

  final Widget tagline;
  final TextStyle? nameStyle;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'WISE',
          style:
              nameStyle ??
              AppTypography.small.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
        ),
        const SizedBox(height: AppSpacing.space4),
        tagline,
      ],
    );
  }
}
