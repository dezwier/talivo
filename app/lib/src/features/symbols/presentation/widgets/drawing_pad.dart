import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/symbols/domain/ink.dart';
import 'package:archipelago/src/features/symbols/domain/trace_check.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/glyph_paint.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_font.dart';

/// The strokes drawn on a [DrawingPad], oldest first.
class DrawingPadController extends ChangeNotifier {
  final List<InkStroke> _strokes = [];
  List<InkPoint>? _current;

  /// The finished strokes and the one being drawn.
  List<InkStroke> get strokes => [..._strokes, if (_current case final points? when points.isNotEmpty) InkStroke(points)];
  bool get isEmpty => _strokes.isEmpty && (_current?.isEmpty ?? true);

  void _down(InkPoint point) {
    _current = [point];
    notifyListeners();
  }

  void _move(InkPoint point) {
    _current?.add(point);
    notifyListeners();
  }

  void _up() {
    final points = _current;
    _current = null;
    if (points != null && points.isNotEmpty) _strokes.add(InkStroke(points));
    notifyListeners();
  }

  /// Takes the last stroke away.
  void undo() {
    if (_current != null) {
      _current = null;
    } else if (_strokes.isNotEmpty) {
      _strokes.removeLast();
    }
    notifyListeners();
  }

  void clear() {
    _current = null;
    _strokes.clear();
    notifyListeners();
  }
}

/// A square to draw a symbol in with a finger. It takes every touch on it at once, so a stroke
/// never scrolls the page or swipes the lesson away. Under the ink it can show the symbol:
/// [guide] faintly (to trace), [answer] clearly (the right one, after the drawing), and [missed]
/// in red (the parts of the symbol a tracing did not reach).
class DrawingPad extends StatelessWidget {
  const DrawingPad({
    super.key,
    required this.controller,
    required this.side,
    this.enabled = true,
    this.guide,
    this.answer,
    this.missed,
  });

  final DrawingPadController controller;

  /// The pad's width and height.
  final double side;
  final bool enabled;
  final String? guide;
  final String? answer;
  final GlyphMask? missed;

  static const padKey = 'symbol-drawing-pad';

  InkPoint _point(Offset at) => InkPoint(
        at.dx.clamp(0.0, side).toDouble(),
        at.dy.clamp(0.0, side).toDouble(),
        DateTime.now().millisecondsSinceEpoch,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = symbolFont(DefaultTextStyle.of(context).style);
    return RawGestureDetector(
      // Wins every gesture that starts on the pad: no scroll, flip or edge swipe takes a stroke.
      gestures: {
        EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
      },
      child: Listener(
        key: const ValueKey<String>(padKey),
        behavior: HitTestBehavior.opaque,
        onPointerDown: enabled ? (event) => controller._down(_point(event.localPosition)) : null,
        onPointerMove: enabled ? (event) => controller._move(_point(event.localPosition)) : null,
        onPointerUp: enabled ? (_) => controller._up() : null,
        onPointerCancel: enabled ? (_) => controller._up() : null,
        child: Container(
          width: side,
          height: side,
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.3), width: 1.5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => CustomPaint(
                size: Size.square(side),
                painter: _PadPainter(
                  strokes: controller.strokes,
                  guide: guide,
                  answer: answer,
                  missed: missed,
                  style: style,
                  ink: scheme.onSurface,
                  faint: scheme.onSurface.withValues(alpha: 0.14),
                  answerInk: scheme.primary.withValues(alpha: 0.55),
                  lines: scheme.outline.withValues(alpha: 0.16),
                  missedInk: scheme.error.withValues(alpha: 0.75),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter({
    required this.strokes,
    required this.guide,
    required this.answer,
    required this.missed,
    required this.style,
    required this.ink,
    required this.faint,
    required this.answerInk,
    required this.lines,
    required this.missedInk,
  });

  final List<InkStroke> strokes;
  final String? guide;
  final String? answer;
  final GlyphMask? missed;
  final TextStyle style;
  final Color ink;
  final Color faint;
  final Color answerInk;
  final Color lines;
  final Color missedInk;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    // The writing square's cross, as in a practice book.
    final line = Paint()
      ..color = lines
      ..strokeWidth = 1;
    canvas.drawLine(Offset(side / 2, 0), Offset(side / 2, side), line);
    canvas.drawLine(Offset(0, side / 2), Offset(side, side / 2), line);
    if (guide case final symbol?) paintGlyph(canvas, symbol, padSize: side, style: style.copyWith(color: faint));
    if (answer case final symbol?) paintGlyph(canvas, symbol, padSize: side, style: style.copyWith(color: answerInk));
    if (missed case final mask?) {
      final cell = side / mask.size;
      final paint = Paint()..color = missedInk;
      for (var y = 0; y < mask.size; y++) {
        for (var x = 0; x < mask.size; x++) {
          if (mask.at(x, y)) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5), paint);
        }
      }
    }
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = side * 0.032;
    for (final stroke in strokes) {
      if (stroke.points.length == 1) {
        final p = stroke.points.first;
        canvas.drawCircle(Offset(p.x, p.y), pen.strokeWidth / 2, Paint()..color = ink);
        continue;
      }
      final path = Path()..moveTo(stroke.points.first.x, stroke.points.first.y);
      for (final p in stroke.points.skip(1)) {
        path.lineTo(p.x, p.y);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(covariant _PadPainter old) => true;
}
