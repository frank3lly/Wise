import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';

/// Deterministic monochrome cover families used for books without artwork.
enum FallbackCoverVariant {
  moon,
  stamp,
  lines,
  grid,
  rings,
  slope,
  type,
  paper,
  indexCard,
  bars;

  bool get isLight => this == paper || this == indexCard;
}

FallbackCoverVariant fallbackCoverVariantFor(String seed) {
  var hash = 2166136261;
  for (final unit in seed.codeUnits) {
    hash ^= unit;
    hash = (hash * 16777619) & 0x7fffffff;
  }
  return FallbackCoverVariant.values[hash % FallbackCoverVariant.values.length];
}

/// The deliberate monochrome cover used when a book has no image.
class FallbackBookCover extends StatelessWidget {
  const FallbackBookCover({
    super.key,
    required this.title,
    this.author,
    this.seed,
    this.variant,
  });

  final String title;
  final String? author;

  /// Stable seed, normally the book id or file hash.
  final String? seed;

  /// Optional explicit override for tests and previews.
  final FallbackCoverVariant? variant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayTitle = title.trim().isEmpty ? 'Untitled' : title.trim();
    final resolved = variant ?? fallbackCoverVariantFor(seed ?? displayTitle);
    final light = resolved.isLight;
    final background = light ? AppColors.paper : AppColors.surfaceDark;
    final titleColor = light ? AppColors.ink : AppColors.paper;
    final authorColor = light ? AppColors.ink : AppColors.muted;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final titleSize = (width * 0.115).clamp(8.0, 19.0);
          final authorSize = (width * 0.075).clamp(7.0, 10.0);
          final padding = (width * 0.08).clamp(3.0, 12.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _CoverVariantPainter(
                  variant: resolved,
                  background: background,
                  ink: titleColor,
                  line: light ? AppColors.ink : AppColors.lineDark,
                  muted: light ? AppColors.stone : AppColors.stone,
                ),
              ),
              Positioned(
                left: padding,
                right: padding,
                bottom: padding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bookTitle.copyWith(
                        color: titleColor,
                        fontSize: titleSize,
                        height: 1.15,
                      ),
                    ),
                    if (author != null && author!.trim().isNotEmpty) ...[
                      SizedBox(height: padding * 0.55),
                      Text(
                        author!.trim().toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(
                          color: authorColor,
                          fontSize: authorSize,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CoverVariantPainter extends CustomPainter {
  const _CoverVariantPainter({
    required this.variant,
    required this.background,
    required this.ink,
    required this.line,
    required this.muted,
  });

  final FallbackCoverVariant variant;
  final Color background;
  final Color ink;
  final Color line;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final short = math.min(w, h);
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    switch (variant) {
      case FallbackCoverVariant.moon:
        canvas.drawCircle(
          Offset(w * 0.72, h * 0.22),
          short * 0.22,
          Paint()..color = AppColors.paper,
        );
        _slope(canvas, w, h, AppColors.lineDark);
      case FallbackCoverVariant.stamp:
        canvas.drawCircle(
          Offset(w * 0.55, h * 0.28),
          short * 0.25,
          Paint()..color = AppColors.paper,
        );
        canvas.drawCircle(
          Offset(w * 0.62, h * 0.3),
          short * 0.14,
          Paint()..color = AppColors.surfaceDark,
        );
        _slope(canvas, w, h, AppColors.lineDark);
      case FallbackCoverVariant.lines:
        final paint = Paint()
          ..color = AppColors.lineDark
          ..strokeWidth = 1;
        for (var y = h * 0.12; y < h * 0.62; y += 7) {
          canvas.drawLine(Offset(w * 0.1, y), Offset(w * 0.9, y), paint);
        }
      case FallbackCoverVariant.grid:
        final paint = Paint()
          ..color = AppColors.lineDark
          ..strokeWidth = 1;
        for (var x = w * 0.14; x < w * 0.9; x += 10) {
          canvas.drawLine(Offset(x, h * 0.08), Offset(x, h * 0.64), paint);
        }
        for (var y = h * 0.08; y < h * 0.64; y += 10) {
          canvas.drawLine(Offset(w * 0.14, y), Offset(w * 0.9, y), paint);
        }
      case FallbackCoverVariant.rings:
        final paint = Paint()
          ..color = AppColors.stone
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        for (var i = 1; i <= 4; i++) {
          canvas.drawCircle(Offset(w * 0.5, h * 0.32), short * 0.06 * i, paint);
        }
      case FallbackCoverVariant.slope:
        _slope(canvas, w, h, AppColors.lineDark);
        final stone = Rect.fromCenter(
          center: Offset(w * 0.34, h * 0.48),
          width: short * 0.24,
          height: short * 0.22,
        );
        canvas.drawOval(stone, Paint()..color = AppColors.paper);
        final cut = Rect.fromCenter(
          center: Offset(w * 0.38, h * 0.47),
          width: short * 0.11,
          height: short * 0.1,
        );
        canvas.drawOval(cut, Paint()..color = AppColors.surfaceDark);
      case FallbackCoverVariant.type:
        final painter = TextPainter(
          text: TextSpan(
            text: 'W',
            style: AppTypography.display.copyWith(
              fontSize: h * 0.66,
              color: AppColors.paper,
              height: 1,
              letterSpacing: -4,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(w * 0.08, h * 0.04));
      case FallbackCoverVariant.paper:
        final paint = Paint()
          ..color = AppColors.ink
          ..strokeWidth = 1;
        for (var i = 0; i < 4; i++) {
          final y = h * 0.12 + i * 12.0;
          canvas.drawLine(Offset(w * 0.12, y), Offset(w * 0.88, y), paint);
        }
      case FallbackCoverVariant.indexCard:
        final paint = Paint()
          ..color = AppColors.stone
          ..strokeWidth = 1;
        for (var i = 0; i < 6; i++) {
          final inset = w * (0.1 + i * 0.07);
          canvas.drawRect(
            Rect.fromLTWH(inset, h * 0.1, w - inset * 2, h * 0.4),
            paint..style = PaintingStyle.stroke,
          );
        }
      case FallbackCoverVariant.bars:
        final paint = Paint()..color = AppColors.lineDark;
        final barCount = 8;
        final gap = w * 0.025;
        final barWidth = (w * 0.74 - gap * (barCount - 1)) / barCount;
        for (var i = 0; i < barCount; i++) {
          final top = h * (0.2 + (i % 4) * 0.055);
          canvas.drawRect(
            Rect.fromLTWH(
              w * 0.13 + i * (barWidth + gap),
              top,
              barWidth,
              h * 0.42,
            ),
            paint,
          );
        }
    }
    canvas.restore();
  }

  void _slope(Canvas canvas, double w, double h, Color color) {
    final slope = Path()
      ..moveTo(0, h * 0.78)
      ..lineTo(w * 0.52, h * 0.6)
      ..lineTo(w, h * 0.68)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(slope, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CoverVariantPainter oldDelegate) {
    return oldDelegate.variant != variant ||
        oldDelegate.background != background ||
        oldDelegate.ink != ink ||
        oldDelegate.line != line ||
        oldDelegate.muted != muted;
  }
}
