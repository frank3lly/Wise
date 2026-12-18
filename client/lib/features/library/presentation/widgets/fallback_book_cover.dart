import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';

/// The deliberate monochrome cover used when a book has no image.
class FallbackBookCover extends StatelessWidget {
  const FallbackBookCover({
    super.key,
    required this.title,
    this.author,
  });

  final String title;
  final String? author;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayTitle = title.trim().isEmpty ? 'Untitled' : title.trim();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final titleSize = (width * 0.11).clamp(8.0, 18.0);
          final authorSize = (width * 0.075).clamp(7.0, 10.0);
          final padding = (width * 0.08).clamp(3.0, 12.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: const _CoverShapesPainter()),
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
                        color: AppColors.paper,
                        fontSize: titleSize,
                        height: 1.2,
                      ),
                    ),
                    if (author != null && author!.trim().isNotEmpty) ...[
                      SizedBox(height: padding * 0.6),
                      Text(
                        author!.trim().toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(
                          color: AppColors.muted,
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

class _CoverShapesPainter extends CustomPainter {
  const _CoverShapesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final short = math.min(width, height);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.surfaceDark,
    );

    final moon = Paint()..color = AppColors.paper;
    canvas.drawCircle(
      Offset(width * 0.74, height * 0.2),
      short * 0.1,
      moon,
    );
    canvas.drawCircle(
      Offset(width * 0.74 - short * 0.045, height * 0.2 - short * 0.02),
      short * 0.02,
      Paint()..color = AppColors.surfaceDark,
    );

    final slope = Path()
      ..moveTo(0, height * 0.78)
      ..lineTo(width * 0.48, height * 0.64)
      ..lineTo(width, height * 0.7)
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();
    canvas.drawPath(slope, Paint()..color = AppColors.lineDark);

    final stone = Rect.fromLTWH(
      width * 0.12,
      height * 0.6,
      width * 0.18,
      height * 0.11,
    );
    canvas.drawRect(stone, Paint()..color = AppColors.muted);
    canvas.drawRect(
      stone,
      Paint()
        ..color = AppColors.paper
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final readerX = width * 0.6;
    final readerY = height * 0.58;
    canvas.drawCircle(
      Offset(readerX, readerY),
      short * 0.045,
      Paint()..color = AppColors.paper,
    );
    final body = Path()
      ..moveTo(readerX, readerY + short * 0.04)
      ..lineTo(readerX - short * 0.03, readerY + short * 0.13)
      ..lineTo(readerX + short * 0.04, readerY + short * 0.13)
      ..close();
    canvas.drawPath(body, Paint()..color = AppColors.paper);
    canvas.drawRect(
      Rect.fromLTWH(
        readerX - short * 0.055,
        readerY + short * 0.11,
        short * 0.11,
        short * 0.015,
      ),
      Paint()..color = AppColors.paper,
    );

    canvas.drawRect(
      Rect.fromLTWH(0, height * 0.64, width, 1),
      Paint()..color = AppColors.lineDark,
    );
  }

  @override
  bool shouldRepaint(covariant _CoverShapesPainter oldDelegate) => false;
}
