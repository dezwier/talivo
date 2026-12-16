import 'dart:math' as math;

import 'package:flutter/material.dart';

/// One of the profile avatars' palettes (`LfdAvatar` in lfd_account): a ground and two shape
/// colours.
class AvatarStylePalette {
  const AvatarStylePalette(this.background, this.primary, this.secondary);

  final Color background;
  final Color primary;
  final Color secondary;
}

// The avatars' palettes (lfd_account avatars.dart).
const kAvatarStylePalettes = <AvatarStylePalette>[
  AvatarStylePalette(Color(0xFF2F4858), Color(0xFFF2E8CF), Color(0xFF86BBD8)), // 0 slate
  AvatarStylePalette(Color(0xFFC8553D), Color(0xFFF6E7CB), Color(0xFF2D3047)), // 1 terracotta
  AvatarStylePalette(Color(0xFF8AA899), Color(0xFFF4F1DE), Color(0xFF3D405B)), // 2 sage
  AvatarStylePalette(Color(0xFFE0A458), Color(0xFF2B2D42), Color(0xFFFFF8E8)), // 3 ochre
  AvatarStylePalette(Color(0xFF1D3557), Color(0xFFE9C46A), Color(0xFFA8DADC)), // 4 navy
  AvatarStylePalette(Color(0xFF5E3A5B), Color(0xFFF2CC8F), Color(0xFFE07A5F)), // 5 plum
  AvatarStylePalette(Color(0xFFE9DCC9), Color(0xFF264653), Color(0xFFD17A54)), // 6 sand
  AvatarStylePalette(Color(0xFF2A4D3E), Color(0xFFD9C5A0), Color(0xFF7FB685)), // 7 forest
];

/// Flat shapes in the avatars' palettes, drawn in code: the motifs of a wide band (theory cards,
/// hub cards) and how a seed picks one.
abstract final class AvatarStyleArt {
  static const motifs = 8;
  static int get palettes => kAvatarStylePalettes.length;

  /// (motif, palette) for [seed]: the motif steps by one and the palette by three from one seed to
  /// the next, so 64 seeds in a row each look different.
  static (int, int) choice(int seed) {
    final id = seed.abs();
    return (id % motifs, (3 * id + id ~/ motifs) % palettes);
  }

  static Paint fill(Color color) => Paint()
    ..color = color
    ..isAntiAlias = true;

  /// Motif [motif] in [palette] across a wide box. One unit is the box's height; the shapes sit
  /// mostly to the right and the bottom, so text top-left and bottom-left stays on calm ground.
  static void paintBand(Canvas canvas, Size size, {required int motif, required AvatarStylePalette palette}) {
    if (size.isEmpty) return;
    final p = palette;
    final w = size.width / size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.height);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, 1), fill(p.background));
    // Shapes a touch softer than the avatars': they sit behind text.
    final a = fill(p.primary.withValues(alpha: 0.9));
    final b = fill(p.secondary.withValues(alpha: 0.85));
    switch (motif % motifs) {
      case 0: // a sun over rolling hills
        canvas.drawCircle(Offset(w * 0.72, 0.42), 0.22, a);
        canvas.drawPath(hills(w, 0.70, 0.10, 1.6, 0.3, bottom: 1.01), b);
        canvas.drawPath(hills(w, 0.84, 0.07, 2.4, 1.1, bottom: 1.01), a);
      case 1: // overlapping circles along the bottom
        for (var i = 0, x = w * 0.30; x < w + 0.4; i++, x += 0.42) {
          canvas.drawCircle(Offset(x, 1.0), 0.34, i.isEven ? a : b);
        }
      case 2: // arcs from the bottom-right corner
        for (var r = 1.5, i = 0; r > 0.1; r -= 0.24, i++) {
          canvas.drawCircle(Offset(w, 1.05), r, i.isEven ? a : fill(p.background));
        }
        canvas.drawCircle(Offset(w, 1.05), 0.14, b);
      case 3: // diagonal stripes on the right
        for (var i = 0; i < 4; i++) {
          canvas.drawPath(_band(w * 0.45 + i * 0.36, 0.16), i.isEven ? a : b);
        }
      case 4: // a grid of dots
        const step = 0.2;
        for (var y = 0.16, row = 0; y < 1; y += step, row++) {
          for (var x = w * 0.42 + (row.isOdd ? step / 2 : 0), col = 0; x < w + 0.1; x += step, col++) {
            canvas.drawCircle(Offset(x, y), (row + col) % 5 == 0 ? 0.06 : 0.035, (row + col) % 5 == 0 ? b : a);
          }
        }
      case 5: // peaks
        canvas.drawPath(triangle(Offset(w * 0.40, 1), Offset(w * 0.62, 0.30), Offset(w * 0.86, 1)), a);
        canvas.drawPath(triangle(Offset(w * 0.66, 1), Offset(w * 0.84, 0.50), Offset(w + 0.1, 1)), b);
        canvas.drawCircle(Offset(w * 0.30, 0.30), 0.09, b);
      case 6: // two circles and where they meet
        _meetingCircles(canvas, Offset(w * 0.66, 0.5), Offset(w * 0.66 + 0.4, 0.5), 0.36, a, b, fill(p.background));
      case 7: // a quarter disc from the corner, a small moon
        canvas.drawCircle(Offset(w, 1), 0.9, a);
        canvas.drawCircle(Offset(w, 1), 0.55, b);
        canvas.drawCircle(Offset(w * 0.45, 0.32), 0.11, a);
    }
    canvas.restore();
  }

  /// A wave across [w] at [base], [amplitude] high, [waves] across, shifted by [phase], filled down
  /// to [bottom].
  static Path hills(double w, double base, double amplitude, double waves, double phase, {required double bottom}) {
    final path = Path()..moveTo(0, bottom);
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final x = w * i / steps;
      path.lineTo(x, base - amplitude * math.sin(phase + waves * 2 * math.pi * i / steps));
    }
    return path
      ..lineTo(w, bottom)
      ..close();
  }

  static Path triangle(Offset a, Offset b, Offset c) => Path()
    ..moveTo(a.dx, a.dy)
    ..lineTo(b.dx, b.dy)
    ..lineTo(c.dx, c.dy)
    ..close();

  static void _meetingCircles(Canvas canvas, Offset c1, Offset c2, double r, Paint a, Paint b, Paint ground) {
    final left = Path()..addOval(Rect.fromCircle(center: c1, radius: r));
    final right = Path()..addOval(Rect.fromCircle(center: c2, radius: r));
    canvas.drawPath(left, a);
    canvas.drawPath(right, b);
    canvas.drawPath(Path.combine(PathOperation.intersect, left, right), ground);
  }

  // A band from the bottom-left to the top-right, [width] wide, starting at [at].
  static Path _band(double at, double width) => Path()
    ..moveTo(at - 0.5, 1.2)
    ..lineTo(at + width - 0.5, 1.2)
    ..lineTo(at + width + 0.7, -0.2)
    ..lineTo(at + 0.7, -0.2)
    ..close();
}

/// A shape of a tall backdrop: which, how far down (its centre), and on which edge.
typedef AvatarStyleColumnShape = ({int motif, double y, bool left});

/// An avatar-style backdrop for any box, the same for a seed every time. A wide box gets one band
/// motif ([AvatarStyleArt.paintBand]); a tall one (a long scrolling path) gets shapes all the way
/// down, one at a time against the left or the right edge, so the middle stays calm.
class AvatarStyleBackdrop extends StatelessWidget {
  const AvatarStyleBackdrop({super.key, required this.seed, this.palette});

  final int seed;

  /// An index into [kAvatarStylePalettes]; by default the seed's.
  final int? palette;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        painter: AvatarStyleBackdropPainter(seed: seed, palette: palette ?? AvatarStyleArt.choice(seed).$2),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class AvatarStyleBackdropPainter extends CustomPainter {
  const AvatarStyleBackdropPainter({required this.seed, required this.palette});

  final int seed;
  final int palette;

  /// Motifs a tall backdrop draws along its edges.
  static const columnMotifs = 7;

  /// The shapes of a tall backdrop of [size]. One unit is the width: the first shape within the
  /// top unit, then one every 0.95–1.35 units, the sides taking turns, the motif stepping by three
  /// so neighbours differ, until past the bottom.
  static List<AvatarStyleColumnShape> column(int seed, Size size) {
    final u = size.width;
    final shapes = <AvatarStyleColumnShape>[];
    if (u <= 0) return shapes;
    var y = u * (0.45 + 0.25 * _noise(seed, 0));
    var motif = seed.abs() % columnMotifs;
    var left = _noise(seed, 1) < 0.5;
    for (var i = 0; y < size.height + 0.2 * u; i++) {
      shapes.add((motif: motif, y: y, left: left));
      y += u * (0.95 + 0.4 * _noise(seed, i + 2));
      motif = (motif + 3) % columnMotifs;
      left = !left;
    }
    return shapes;
  }

  // A number in [0, 1) from (seed, i), the same on every run.
  static double _noise(int seed, int i) {
    var h = (seed * 374761393 + i * 668265263 + 1013904223) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
    h ^= h >> 16;
    return (h & 0xffff) / 0x10000;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final p = kAvatarStylePalettes[palette % kAvatarStylePalettes.length];
    if (size.width >= size.height) {
      AvatarStyleArt.paintBand(canvas, size, motif: AvatarStyleArt.choice(seed).$1, palette: p);
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, AvatarStyleArt.fill(p.background));
    final u = size.width;
    final a = AvatarStyleArt.fill(p.primary.withValues(alpha: 0.9));
    final b = AvatarStyleArt.fill(p.secondary.withValues(alpha: 0.85));
    final ground = AvatarStyleArt.fill(p.background);
    for (final shape in column(seed, size)) {
      _paintShape(canvas, shape, size.width, u, a, b, ground);
    }
    // Low hills where the path ends.
    canvas.save();
    canvas.translate(0, size.height);
    canvas.scale(u);
    canvas.drawPath(AvatarStyleArt.hills(1, -0.16, 0.035, 1.2, seed * 0.7, bottom: 0.01), b);
    canvas.drawPath(AvatarStyleArt.hills(1, -0.07, 0.03, 1.8, seed * 1.3 + 1, bottom: 0.01), a);
    canvas.restore();
    canvas.restore();
  }

  static void _paintShape(
      Canvas canvas, AvatarStyleColumnShape shape, double w, double u, Paint a, Paint b, Paint ground) {
    final y = shape.y;
    // [inward] units from the shape's edge.
    double x(double inward) => shape.left ? inward * u : w - inward * u;
    switch (shape.motif) {
      case 0: // a sun and a small moon
        canvas.drawCircle(Offset(x(0.08), y), 0.2 * u, a);
        canvas.drawCircle(Offset(x(0.40), y - 0.2 * u), 0.055 * u, b);
      case 1: // rings from the edge
        canvas.drawCircle(Offset(x(0), y), 0.40 * u, a);
        canvas.drawCircle(Offset(x(0), y), 0.30 * u, ground);
        canvas.drawCircle(Offset(x(0), y), 0.20 * u, a);
        canvas.drawCircle(Offset(x(0), y), 0.10 * u, b);
      case 2: // a striped half disc
        final centre = Offset(x(0), y);
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: 0.34 * u)));
        canvas.translate(centre.dx, centre.dy);
        canvas.rotate(math.pi / 4);
        for (var k = -3; k <= 3; k++) {
          canvas.drawRect(Rect.fromLTWH((k * 0.12 - 0.04) * u, -0.5 * u, 0.08 * u, u), k.isEven ? a : b);
        }
        canvas.restore();
      case 3: // a patch of dots
        const step = 0.085;
        for (var row = 0; row < 3; row++) {
          for (var col = 0; col < 4; col++) {
            final accent = (row + col) % 5 == 0;
            canvas.drawCircle(
              Offset(x(0.07 + col * step + (row.isOdd ? step / 2 : 0)), y + (row - 1) * step * u),
              (accent ? 0.03 : 0.018) * u,
              accent ? b : a,
            );
          }
        }
      case 4: // peaks
        canvas.drawPath(
            AvatarStyleArt.triangle(
                Offset(x(-0.02), y + 0.16 * u), Offset(x(0.2), y - 0.24 * u), Offset(x(0.48), y + 0.16 * u)),
            a);
        canvas.drawPath(
            AvatarStyleArt.triangle(
                Offset(x(0.26), y + 0.16 * u), Offset(x(0.44), y - 0.06 * u), Offset(x(0.62), y + 0.16 * u)),
            b);
      case 5: // two circles and where they meet
        AvatarStyleArt._meetingCircles(canvas, Offset(x(0.02), y), Offset(x(0.30), y), 0.22 * u, a, b, ground);
      case 6: // a quarter disc, a small moon
        canvas.drawCircle(Offset(x(0), y), 0.36 * u, a);
        canvas.drawCircle(Offset(x(0), y), 0.21 * u, b);
        canvas.drawCircle(Offset(x(0.5), y - 0.28 * u), 0.045 * u, a);
    }
  }

  @override
  bool shouldRepaint(AvatarStyleBackdropPainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.palette != palette;
}
