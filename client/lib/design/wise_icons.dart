import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The Wise custom interface icon set, ported from `design/custom_icons/*.svg`.
///
/// The shapes share one 24-unit grid: a 1.5 stroke, square caps, miter joins,
/// `currentColor` driven by the theme, and the slope as their only gesture.
enum WiseIcons {
  alert,
  all,
  archive,
  arrowLeft,
  arrowRight,
  bookmarkAdd,
  bookmark,
  capture,
  checkCircle,
  check,
  chevronDown,
  chevronLeft,
  chevronRight,
  clock,
  close,
  contents,
  copy,
  edit,
  highlight,
  importDigital,
  importPhysical,
  library,
  locate,
  minus,
  note,
  offline,
  pageNext,
  pagePrev,
  pause,
  plus,
  reading,
  scanIsbn,
  search,
  settings,
  sort,
  starFilled,
  star,
  stats,
  sync,
  translate,
  trash,
  type,
  upload,
  zen,
}

class _IconPathData {
  const _IconPathData(this.d, {this.filled = false});

  final String d;
  final bool filled;
}

class _IconCircleData {
  const _IconCircleData(this.cx, this.cy, this.r, {this.filled = false});

  final double cx;
  final double cy;
  final double r;
  final bool filled;
}

class _IconShape {
  const _IconShape({this.paths = const [], this.circles = const []});

  final List<_IconPathData> paths;
  final List<_IconCircleData> circles;
}

const Map<WiseIcons, _IconShape> _iconShapes = {
  WiseIcons.alert: _IconShape(
    paths: [_IconPathData("M12 3.5L21.5 20.5H2.5Z"), _IconPathData("M12 9V14.5M12 16.8V17.6")],
  ),
  WiseIcons.all: _IconShape(
    paths: [_IconPathData("M4 4H10V10H4Z M14 4H20V10H14Z M4 14H10V20H4Z M14 14H20V20H14Z")],
  ),
  WiseIcons.archive: _IconShape(
    paths: [_IconPathData("M4 4.5H20V8.5H4Z"), _IconPathData("M5.5 8.5V19.5H18.5V8.5"), _IconPathData("M10 12.5H14")],
  ),
  WiseIcons.arrowLeft: _IconShape(
    paths: [_IconPathData("M20.5 16L8.5 9.3"), _IconPathData("M8.5 9.3l1.1 3.85M8.5 9.3l3.9-1")],
  ),
  WiseIcons.arrowRight: _IconShape(
    paths: [_IconPathData("M3.5 16L15.5 9.3"), _IconPathData("M15.5 9.3l-1.1 3.85M15.5 9.3l-3.9-1")],
  ),
  WiseIcons.bookmarkAdd: _IconShape(
    paths: [_IconPathData("M4.5 3H15.5V15L4.5 8.8Z"), _IconPathData("M18.5 5V11M15.5 8H21.5")],
  ),
  WiseIcons.bookmark: _IconShape(
    paths: [_IconPathData("M6.5 3H17.5V15L6.5 8.8Z")],
  ),
  WiseIcons.capture: _IconShape(
    paths: [_IconPathData("M3.5 7.5H7.4L9 5H15L16.6 7.5H20.5V18.5H3.5Z")],
    circles: [_IconCircleData(12.0, 13.0, 3.4)],
  ),
  WiseIcons.checkCircle: _IconShape(
    paths: [_IconPathData("M8 12.4L10.8 15.2L16.4 12.1")],
    circles: [_IconCircleData(12.0, 12.0, 8.5)],
  ),
  WiseIcons.check: _IconShape(
    paths: [_IconPathData("M4 12.6L8.6 17.5L20 11.1")],
  ),
  WiseIcons.chevronDown: _IconShape(
    paths: [_IconPathData("M8.4 9L12 15.5L15.6 9")],
  ),
  WiseIcons.chevronLeft: _IconShape(
    paths: [_IconPathData("M15 8.4L8.5 12L15 15.6")],
  ),
  WiseIcons.chevronRight: _IconShape(
    paths: [_IconPathData("M9 8.4L15.5 12L9 15.6")],
  ),
  WiseIcons.clock: _IconShape(
    paths: [_IconPathData("M12 12L16.5 9.5"), _IconPathData("M12 12L9.2 13.6")],
    circles: [_IconCircleData(12.0, 12.0, 8.0)],
  ),
  WiseIcons.close: _IconShape(
    paths: [_IconPathData("M5.5 4L18.5 20"), _IconPathData("M18.5 6.5L5.5 13.8")],
  ),
  WiseIcons.contents: _IconShape(
    paths: [_IconPathData("M8 5.5H20M8 12H16.5M8 18.5H13"), _IconPathData("M4 4.5V6.5M4 11V13M4 17.5V19.5")],
  ),
  WiseIcons.copy: _IconShape(
    paths: [_IconPathData("M8.5 8.5H19.5V19.5H8.5Z"), _IconPathData("M15.5 4.5H4.5V15.5")],
  ),
  WiseIcons.edit: _IconShape(
    paths: [_IconPathData("M17.8 4L14.2 10"), _IconPathData("M5 19.5L15.5 13.6")],
  ),
  WiseIcons.highlight: _IconShape(
    paths: [_IconPathData("M4 16.5L17 9.2M4 20.5L17 13.2"), _IconPathData("M19 3.5L15.3 9.9")],
  ),
  WiseIcons.importDigital: _IconShape(
    paths: [_IconPathData("M4.5 3H19.5V21H4.5Z"), _IconPathData("M7.5 17L16.5 11.9")],
    circles: [_IconCircleData(12.0, 10.2, 3.4)],
  ),
  WiseIcons.importPhysical: _IconShape(
    paths: [_IconPathData("M6 3.5H19V20.5H6Z"), _IconPathData("M9.5 3.5V20.5"), _IconPathData("M12 14.5H16.5M12 17.5H16.5")],
    circles: [_IconCircleData(14.7, 8.7, 2.6, filled: true)],
  ),
  WiseIcons.library: _IconShape(
    paths: [_IconPathData("M2.5 19.5L21.5 8.8"), _IconPathData("M6 17.5V7.5H8.5V16.1"), _IconPathData("M10.9 14.8V4H13.4V13.4"), _IconPathData("M15.8 12V5H18.3V10.6")],
  ),
  WiseIcons.locate: _IconShape(
    paths: [_IconPathData("M12 2.5V6M12 18V21.5M2.5 12H6M18 12H21.5")],
    circles: [_IconCircleData(12.0, 12.0, 4.2)],
  ),
  WiseIcons.minus: _IconShape(
    paths: [_IconPathData("M5 12H19")],
  ),
  WiseIcons.note: _IconShape(
    paths: [_IconPathData("M6 3H15L18 4.7V21H6Z"), _IconPathData("M15 3V4.7H18"), _IconPathData("M9.5 7V18"), _IconPathData("M12 16.8L17 14")],
  ),
  WiseIcons.offline: _IconShape(
    paths: [_IconPathData("M5 5L19 19")],
    circles: [_IconCircleData(12.0, 12.0, 7.0)],
  ),
  WiseIcons.pageNext: _IconShape(
    paths: [_IconPathData("M5 19.5L21 10.5"), _IconPathData("M21 10.5l-1 3.7M21 10.5l-3.7-1.1")],
    circles: [_IconCircleData(8.8, 14.5, 2.5)],
  ),
  WiseIcons.pagePrev: _IconShape(
    paths: [_IconPathData("M5 19.5L21 10.5"), _IconPathData("M5 19.5l3.7-1M5 19.5l.9 3.1")],
    circles: [_IconCircleData(14.8, 11.1, 2.5)],
  ),
  WiseIcons.pause: _IconShape(
    paths: [_IconPathData("M9.5 8.5V15.5M14.5 8.5V15.5")],
    circles: [_IconCircleData(12.0, 12.0, 8.5)],
  ),
  WiseIcons.plus: _IconShape(
    paths: [_IconPathData("M12 4.5V19.5"), _IconPathData("M5 14.4L19 6.6")],
  ),
  WiseIcons.reading: _IconShape(
    paths: [_IconPathData("M2.5 21L21.5 10.3"), _IconPathData("M8.8 13.4L7.4 16.8"), _IconPathData("M7.4 16.8L5.8 19.1"), _IconPathData("M8.8 13.4L10.4 12.8")],
    circles: [_IconCircleData(13.1, 11.7, 2.9), _IconCircleData(8.5, 11.8, 1.4)],
  ),
  WiseIcons.scanIsbn: _IconShape(
    paths: [_IconPathData("M4 8V4.5H7.5M20 8V4.5H16.5M4 16V19.5H7.5M20 16V19.5H16.5"), _IconPathData("M8 15.5V10.5M10.5 15.5V9.1M13 15.5V7.7M15.5 15.5V6.3")],
  ),
  WiseIcons.search: _IconShape(
    paths: [_IconPathData("M16.2 13.7L21 16.4")],
    circles: [_IconCircleData(10.5, 10.5, 6.5)],
  ),
  WiseIcons.settings: _IconShape(
    paths: [_IconPathData("M3 12.5L21 2.4"), _IconPathData("M3 21.5L21 11.4")],
    circles: [_IconCircleData(8.5, 9.4, 2.6), _IconCircleData(15.5, 14.5, 2.6)],
  ),
  WiseIcons.sort: _IconShape(
    paths: [_IconPathData("M4 7H20M4 12H15M4 17H10")],
  ),
  WiseIcons.starFilled: _IconShape(
    paths: [_IconPathData("M12 3.2L14.9 9.3L21.6 10.2L16.8 14.9L17.9 21.5L12 18.4L6.1 21.5L7.2 14.9L2.4 10.2L9.1 9.3Z", filled: true)],
  ),
  WiseIcons.star: _IconShape(
    paths: [_IconPathData("M12 3.2L14.9 9.3L21.6 10.2L16.8 14.9L17.9 21.5L12 18.4L6.1 21.5L7.2 14.9L2.4 10.2L9.1 9.3Z")],
  ),
  WiseIcons.stats: _IconShape(
    paths: [_IconPathData("M3 20.5H21"), _IconPathData("M6.5 20.5V14.7M11 20.5V12.2M15.5 20.5V9.7"), _IconPathData("M4.5 15.8L20.5 6.8")],
    circles: [_IconCircleData(20.2, 5.6, 1.9)],
  ),
  WiseIcons.sync: _IconShape(
    paths: [_IconPathData("M12 5A7 7 0 0 1 19 12"), _IconPathData("M12 19A7 7 0 0 1 5 12"), _IconPathData("M19 12l-2.6-1.4M19 12l1.4-2.6"), _IconPathData("M5 12l2.6 1.4M5 12l-1.4 2.6")],
    circles: [_IconCircleData(16.95, 16.95, 1.8, filled: true)],
  ),
  WiseIcons.translate: _IconShape(
    paths: [_IconPathData("M3.5 18L8.5 6L13.5 18"), _IconPathData("M5.4 14L10.8 11"), _IconPathData("M15.5 6H21.5M18.5 6V18M15.5 18H21.5")],
  ),
  WiseIcons.trash: _IconShape(
    paths: [_IconPathData("M4 10.5L20 1.5"), _IconPathData("M10.5 4.9L14.5 2.65"), _IconPathData("M5 14L19 6.1L17.4 21H6.6Z")],
  ),
  WiseIcons.type: _IconShape(
    paths: [_IconPathData("M5 19L12 5L19 19"), _IconPathData("M7.5 14L14.5 10")],
  ),
  WiseIcons.upload: _IconShape(
    paths: [_IconPathData("M4 15V20H20V15"), _IconPathData("M7 16L17 10.4"), _IconPathData("M17 10.4l-.9 3.2M17 10.4l-3.3-.9")],
  ),
  WiseIcons.zen: _IconShape(
    paths: [_IconPathData("M3.5 20L20.5 10.5")],
    circles: [_IconCircleData(12.0, 9.0, 6.0)],
  ),
};

final Map<WiseIcons, List<Path>> _compiledPaths = <WiseIcons, List<Path>>{};

List<Path> _pathsFor(WiseIcons icon) {
  return _compiledPaths.putIfAbsent(icon, () {
    final shape = _iconShapes[icon]!;
    return [for (final path in shape.paths) _parseSvgPath(path.d)];
  });
}

/// A Wise interface icon drawn from the custom icon set.
class WiseIcon extends StatelessWidget {
  const WiseIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final WiseIcons icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final theme = Theme.of(context);
    final resolvedSize = size ?? iconTheme.size ?? 24;
    final resolvedColor =
        color ?? iconTheme.color ?? theme.colorScheme.onSurface;
    final visual = SizedBox(
      width: resolvedSize,
      height: resolvedSize,
      child: CustomPaint(
        painter: _WiseIconPainter(icon, resolvedColor),
      ),
    );
    final label = semanticLabel;
    if (label != null) {
      return Semantics(label: label, image: true, child: visual);
    }
    return ExcludeSemantics(child: visual);
  }
}

class _WiseIconPainter extends CustomPainter {
  const _WiseIconPainter(this.icon, this.color);

  final WiseIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    final shape = _iconShapes[icon]!;
    final scale = side / 24;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(scale);
    final paths = _pathsFor(icon);
    for (var index = 0; index < shape.paths.length; index++) {
      final path = paths[index];
      if (shape.paths[index].filled) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
    for (final circle in shape.circles) {
      final center = Offset(circle.cx, circle.cy);
      if (circle.filled) {
        canvas.drawCircle(center, circle.r, fill);
      } else {
        canvas.drawCircle(center, circle.r, stroke);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WiseIconPainter oldDelegate) {
    return oldDelegate.icon != icon || oldDelegate.color != color;
  }
}

final RegExp _pathTokenPattern = RegExp(
  r'[MLHVZACmlhvzac]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
);
final RegExp _pathCommandPattern = RegExp(r'^[A-Za-z]$');

Path _parseSvgPath(String source) {
  final path = Path();
  final tokens = _pathTokenPattern
      .allMatches(source)
      .map((match) => match.group(0)!)
      .toList();
  var index = 0;
  double nextNumber() => double.parse(tokens[index++]);
  String? command;
  var currentX = 0.0;
  var currentY = 0.0;
  var startX = 0.0;
  var startY = 0.0;

  while (index < tokens.length) {
    final token = tokens[index];
    if (_pathCommandPattern.hasMatch(token)) {
      command = token;
      index++;
      if (command == 'Z' || command == 'z') {
        path.close();
        currentX = startX;
        currentY = startY;
        command = null;
        continue;
      }
    }
    final active = command;
    if (active == null) {
      throw FormatException('Missing path command in "$source".');
    }
    switch (active) {
      case 'M':
        final x = nextNumber();
        final y = nextNumber();
        path.moveTo(x, y);
        currentX = x;
        currentY = y;
        startX = x;
        startY = y;
        command = 'L';
      case 'L':
        final x = nextNumber();
        final y = nextNumber();
        path.lineTo(x, y);
        currentX = x;
        currentY = y;
      case 'l':
        final x = currentX + nextNumber();
        final y = currentY + nextNumber();
        path.lineTo(x, y);
        currentX = x;
        currentY = y;
      case 'H':
        final x = nextNumber();
        path.lineTo(x, currentY);
        currentX = x;
      case 'h':
        final x = currentX + nextNumber();
        path.lineTo(x, currentY);
        currentX = x;
      case 'V':
        final y = nextNumber();
        path.lineTo(currentX, y);
        currentY = y;
      case 'v':
        final y = currentY + nextNumber();
        path.lineTo(currentX, y);
        currentY = y;
      case 'A':
      case 'a':
        final rx = nextNumber();
        final ry = nextNumber();
        final rotation = nextNumber();
        final largeArc = nextNumber() != 0;
        final sweep = nextNumber() != 0;
        var x = nextNumber();
        var y = nextNumber();
        if (active == 'a') {
          x += currentX;
          y += currentY;
        }
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx.abs(), ry.abs()),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
        currentX = x;
        currentY = y;
      default:
        throw FormatException('Unsupported path command "$active".');
    }
  }
  return path;
}
