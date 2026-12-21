import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../domain/statistics.dart';
import '../statistics_format.dart';

/// A quiet Sisyphus climb line driven by real daily reading statistics.
class JourneySlopeChart extends StatelessWidget {
  const JourneySlopeChart({super.key, required this.days, this.height = 96});

  final List<DailyStat> days;
  final double height;

  /// Climb levels from 0 (baseline) through 1 (top) in chart order.
  List<double> get levels => computeJourneyLevels(days);

  /// Readable real-data summary exposed to accessibility semantics.
  String get summaryLabel {
    var totalSeconds = 0;
    var activeDays = 0;
    for (final day in days) {
      totalSeconds += day.durationSeconds;
      if (day.durationSeconds > 0) activeDays++;
    }
    return 'Reading journey: ${formatReadingDuration(totalSeconds)} over '
        '${days.length} days, $activeDays active days';
  }

  static List<double> computeJourneyLevels(List<DailyStat> days) {
    if (days.isEmpty) return const [];
    var maxDuration = 0;
    for (final day in days) {
      if (day.durationSeconds > maxDuration) {
        maxDuration = day.durationSeconds;
      }
    }
    if (maxDuration <= 0) {
      return List<double>.filled(days.length, 0.0);
    }
    var level = 0.0;
    final values = <double>[];
    for (final day in days) {
      if (day.durationSeconds > 0) {
        final ratio = day.durationSeconds / maxDuration;
        level = (level + 0.10 + ratio * 0.30).clamp(0.0, 1.0);
      } else {
        level = (level - 0.04).clamp(0.0, 1.0);
      }
      values.add(level);
    }
    return values;
  }

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final levels = computeJourneyLevels(days);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final visual = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: levels.last),
            duration: reduceMotion ? Duration.zero : AppMotion.normal,
            curve: AppMotion.curve,
            builder: (context, _, child) {
              return CustomPaint(
                painter: _JourneySlopePainter(
                  levels: levels,
                  foreground: foreground,
                  reference: outline.withValues(alpha: 0.55),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              formatShortDate(days.first.day.toLocalDateTime()),
              style: AppTypography.meta.copyWith(color: muted),
            ),
            Text(
              formatShortDate(days.last.day.toLocalDateTime()),
              style: AppTypography.meta.copyWith(color: muted),
            ),
          ],
        ),
      ],
    );

    return Semantics(
      label: summaryLabel,
      excludeSemantics: true,
      child: ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey('stats-journey'),
          width: double.infinity,
          child: visual,
        ),
      ),
    );
  }
}

class _JourneySlopePainter extends CustomPainter {
  const _JourneySlopePainter({
    required this.levels,
    required this.foreground,
    required this.reference,
  });

  final List<double> levels;
  final Color foreground;
  final Color reference;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || levels.isEmpty) return;
    const padding = 8.0;
    final left = padding;
    final right = math.max(padding, size.width - padding);
    final top = padding;
    final bottom = math.max(padding, size.height - padding);

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // Quiet diagonal reference slope.
    canvas.drawLine(
      Offset(left, bottom),
      Offset(right, top),
      Paint()
        ..color = reference
        ..strokeWidth = AppBorders.width,
    );

    final points = <Offset>[];
    final count = levels.length;
    for (var index = 0; index < count; index++) {
      final t = count == 1 ? 0.5 : index / (count - 1);
      final x = left + (right - left) * t;
      final level = levels[index].clamp(0.0, 1.0);
      final y = bottom - (bottom - top) * level;
      points.add(Offset(x, y));
    }

    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var index = 1; index < points.length; index++) {
        path.lineTo(points[index].dx, points[index].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = foreground
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final stone = points.last;
    if (size.width >= 280) {
      final readerX = stone.dx - 5;
      final readerY = stone.dy + 3;
      final figure = Path()
        ..moveTo(readerX - 2, readerY + 7)
        ..lineTo(readerX, readerY + 1)
        ..lineTo(readerX + 3, readerY + 2)
        ..lineTo(readerX + 4, readerY + 7)
        ..close();
      canvas.drawPath(figure, Paint()..color = reference);
    }
    canvas.drawOval(
      Rect.fromCenter(center: stone, width: 13, height: 12),
      Paint()..color = foreground,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _JourneySlopePainter oldDelegate) {
    return oldDelegate.levels != levels ||
        oldDelegate.foreground != foreground ||
        oldDelegate.reference != reference;
  }
}
