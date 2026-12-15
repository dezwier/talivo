import 'package:flutter/material.dart';

/// Paints the course trail: a stone road through the panorama, sunlit gold
/// up to [travelledUntil] (an index into [points]) and pale stone after it,
/// with stepping stones down its middle.
class CourseGooseTrailPainter extends CustomPainter {
  const CourseGooseTrailPainter({
    required this.points,
    required this.travelledUntil,
    required this.brightness,
  });

  final List<Offset> points;

  /// Last index of [points] that is already walked; -1 when none is.
  final int travelledUntil;
  final Brightness brightness;

  static const _bodyWidth = 12.0;
  static const _edgeWidth = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final dark = brightness == Brightness.dark;
    final split = travelledUntil.clamp(-1, points.length - 1);
    final full = _polyline(0, points.length - 1);
    final travelled = split > 0 ? _polyline(0, split) : null;
    final ahead = split < points.length - 1
        ? _polyline(split < 0 ? 0 : split, points.length - 1)
        : null;
    final bounds = full.getBounds().inflate(_bodyWidth);
    final palette = dark ? _TrailPalette.dark : _TrailPalette.light;

    // Ground shadow under the whole road, so it sits in the painting.
    canvas.save();
    canvas.translate(0, dark ? 0 : 2);
    canvas.drawPath(
      full,
      _stroke(palette.ground, _bodyWidth + 6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dark ? 5 : 3),
    );
    canvas.restore();

    if (ahead != null) {
      canvas.drawPath(
        ahead,
        _stroke(palette.aheadEdge, _bodyWidth + 2 * _edgeWidth),
      );
      canvas.drawPath(
        ahead,
        _stroke(null, _bodyWidth)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.aheadBody,
          ).createShader(bounds),
      );
      _dashes(canvas, ahead, palette.aheadStones, dash: 6, gap: 9, width: 2.6);
    }

    if (travelled != null) {
      canvas.drawPath(
        travelled,
        _stroke(palette.glow, _bodyWidth + (dark ? 12 : 8))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, dark ? 7 : 5),
      );
      canvas.drawPath(
        travelled,
        _stroke(palette.travelledEdge, _bodyWidth + 2 * _edgeWidth),
      );
      canvas.drawPath(
        travelled,
        _stroke(null, _bodyWidth)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.travelledBody,
          ).createShader(bounds),
      );
      // A thin sheen along the upper side of the walked road.
      canvas.save();
      canvas.translate(0, -2.2);
      canvas.drawPath(travelled, _stroke(palette.sheen, 2.2));
      canvas.restore();
      _dashes(canvas, travelled, palette.travelledStones,
          dash: 0.1, gap: 13, width: 3.6);
    }
  }

  Path _polyline(int from, int to) {
    final path = Path()..moveTo(points[from].dx, points[from].dy);
    for (var i = from + 1; i <= to; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }

  Paint _stroke(Color? color, double width) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width;
    if (color != null) paint.color = color;
    return paint;
  }

  void _dashes(
    Canvas canvas,
    Path path,
    Color color, {
    required double dash,
    required double gap,
    required double width,
  }) {
    final paint = _stroke(color, width);
    for (final metric in path.computeMetrics()) {
      var d = gap / 2;
      while (d < metric.length) {
        final end = (d + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CourseGooseTrailPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.travelledUntil != travelledUntil ||
        oldDelegate.brightness != brightness;
  }
}

class _TrailPalette {
  const _TrailPalette({
    required this.ground,
    required this.aheadEdge,
    required this.aheadBody,
    required this.aheadStones,
    required this.glow,
    required this.travelledEdge,
    required this.travelledBody,
    required this.sheen,
    required this.travelledStones,
  });

  final Color ground;
  final Color aheadEdge;
  final List<Color> aheadBody;
  final Color aheadStones;
  final Color glow;
  final Color travelledEdge;
  final List<Color> travelledBody;
  final Color sheen;
  final Color travelledStones;

  /// Parchment road on the bright, hazy painting.
  static const light = _TrailPalette(
    ground: Color(0x2E3B3423),
    aheadEdge: Color(0x52857A5E),
    aheadBody: [Color(0xF2FBF7EC), Color(0xE6EFE9DA)],
    aheadStones: Color(0xFFD3C9AE),
    glow: Color(0x55F5C542),
    travelledEdge: Color(0xB3C08B16),
    travelledBody: [Color(0xFFFBE7A6), Color(0xFFF1C95E)],
    sheen: Color(0x8CFFFFFF),
    travelledStones: Color(0xE6FFFFFF),
  );

  /// On the dusk board the road ahead is moonlit stone, kept opaque so it
  /// does not read as one more dark shape, and the walked road glows.
  static const dark = _TrailPalette(
    ground: Color(0x66000000),
    aheadEdge: Color(0x33D9E4D3),
    aheadBody: [Color(0xFFB4C1AF), Color(0xFF9CA39A)],
    aheadStones: Color(0xFF7E877B),
    glow: Color(0x73F0BE3C),
    travelledEdge: Color(0xFFB98A1A),
    travelledBody: [Color(0xFFFBE08A), Color(0xFFE5B43D)],
    sheen: Color(0x80FFF8DC),
    travelledStones: Color(0xFFFFF6D6),
  );
}
