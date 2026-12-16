import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The picture of a theory card without an image (or whose image does not load): abstract shapes in
/// muted colours, drawn in code, like the profile avatars (`LfdAvatar` in lfd_account: the same
/// palettes, motifs made for a wide band). The card's id picks one, always the same for a card;
/// cards next to each other get a different motif and palette.
class TheoryCardArt extends StatelessWidget {
  const TheoryCardArt({super.key, required this.seed});

  /// The card's id.
  final int seed;

  static const motifs = 8;
  static const palettes = 8;

  /// (motif, palette) for [seed]: the motif steps by one and the palette by three from one id to
  /// the next, so 64 ids in a row each look different.
  static (int, int) choice(int seed) {
    final id = seed.abs();
    return (id % motifs, (3 * id + id ~/ motifs) % palettes);
  }

  @override
  Widget build(BuildContext context) {
    final (motif, palette) = choice(seed);
    return ExcludeSemantics(
      child: CustomPaint(painter: TheoryCardArtPainter(motif: motif, palette: palette), child: const SizedBox.expand()),
    );
  }
}

class _Palette {
  const _Palette(this.background, this.primary, this.secondary);

  final Color background;
  final Color primary;
  final Color secondary;
}

// The avatars' palettes (lfd_account avatars.dart).
const _palettes = <_Palette>[
  _Palette(Color(0xFF2F4858), Color(0xFFF2E8CF), Color(0xFF86BBD8)), // slate
  _Palette(Color(0xFFC8553D), Color(0xFFF6E7CB), Color(0xFF2D3047)), // terracotta
  _Palette(Color(0xFF8AA899), Color(0xFFF4F1DE), Color(0xFF3D405B)), // sage
  _Palette(Color(0xFFE0A458), Color(0xFF2B2D42), Color(0xFFFFF8E8)), // ochre
  _Palette(Color(0xFF1D3557), Color(0xFFE9C46A), Color(0xFFA8DADC)), // navy
  _Palette(Color(0xFF5E3A5B), Color(0xFFF2CC8F), Color(0xFFE07A5F)), // plum
  _Palette(Color(0xFFE9DCC9), Color(0xFF264653), Color(0xFFD17A54)), // sand
  _Palette(Color(0xFF2A4D3E), Color(0xFFD9C5A0), Color(0xFF7FB685)), // forest
];

/// Draws motif [motif] in palette [palette] across any box. One unit is the box's height; the
/// shapes sit mostly to the right and the bottom, so the label top-left and the key bottom-left
/// stay on calm ground.
class TheoryCardArtPainter extends CustomPainter {
  const TheoryCardArtPainter({required this.motif, required this.palette});

  final int motif;
  final int palette;

  static Paint _fill(Color color) => Paint()
    ..color = color
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final p = _palettes[palette % _palettes.length];
    final w = size.width / size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.height);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, 1), _fill(p.background));
    // Shapes a touch softer than the avatars': they sit behind text.
    final a = _fill(p.primary.withValues(alpha: 0.9));
    final b = _fill(p.secondary.withValues(alpha: 0.85));
    switch (motif % motifCount) {
      case 0: // a sun over rolling hills
        canvas.drawCircle(Offset(w * 0.72, 0.42), 0.22, a);
        canvas.drawPath(_hills(w, 0.70, 0.10, 1.6, 0.3), b);
        canvas.drawPath(_hills(w, 0.84, 0.07, 2.4, 1.1), a);
      case 1: // overlapping circles along the bottom
        for (var i = 0, x = w * 0.30; x < w + 0.4; i++, x += 0.42) {
          canvas.drawCircle(Offset(x, 1.0), 0.34, i.isEven ? a : b);
        }
      case 2: // arcs from the bottom-right corner
        for (var r = 1.5, i = 0; r > 0.1; r -= 0.24, i++) {
          canvas.drawCircle(Offset(w, 1.05), r, i.isEven ? a : _fill(p.background));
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
        canvas.drawPath(_triangle(Offset(w * 0.40, 1), Offset(w * 0.62, 0.30), Offset(w * 0.86, 1)), a);
        canvas.drawPath(_triangle(Offset(w * 0.66, 1), Offset(w * 0.84, 0.50), Offset(w + 0.1, 1)), b);
        canvas.drawCircle(Offset(w * 0.30, 0.30), 0.09, b);
      case 6: // two circles and where they meet
        final left = Path()..addOval(Rect.fromCircle(center: Offset(w * 0.66, 0.5), radius: 0.36));
        final right = Path()..addOval(Rect.fromCircle(center: Offset(w * 0.66 + 0.4, 0.5), radius: 0.36));
        canvas.drawPath(left, a);
        canvas.drawPath(right, b);
        canvas.drawPath(Path.combine(PathOperation.intersect, left, right), _fill(p.background));
      case 7: // a quarter disc from the corner, a small moon
        canvas.drawCircle(Offset(w, 1), 0.9, a);
        canvas.drawCircle(Offset(w, 1), 0.55, b);
        canvas.drawCircle(Offset(w * 0.45, 0.32), 0.11, a);
    }
    canvas.restore();
  }

  static const motifCount = TheoryCardArt.motifs;

  // A wave across the whole width at [base], [amplitude] high, [waves] across, shifted by [phase].
  static Path _hills(double w, double base, double amplitude, double waves, double phase) {
    final path = Path()..moveTo(0, 1.01);
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final x = w * i / steps;
      path.lineTo(x, base - amplitude * math.sin(phase + waves * 2 * math.pi * i / steps));
    }
    return path
      ..lineTo(w, 1.01)
      ..close();
  }

  static Path _triangle(Offset a, Offset b, Offset c) => Path()
    ..moveTo(a.dx, a.dy)
    ..lineTo(b.dx, b.dy)
    ..lineTo(c.dx, c.dy)
    ..close();

  // A band from the bottom-left to the top-right, [width] wide, starting at [at].
  static Path _band(double at, double width) => Path()
    ..moveTo(at - 0.5, 1.2)
    ..lineTo(at + width - 0.5, 1.2)
    ..lineTo(at + width + 0.7, -0.2)
    ..lineTo(at + 0.7, -0.2)
    ..close();

  @override
  bool shouldRepaint(TheoryCardArtPainter oldDelegate) =>
      oldDelegate.motif != motif || oldDelegate.palette != palette;
}
