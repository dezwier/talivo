import 'dart:math';

/// A point of a stroke on the drawing pad: where (in the pad's own units) and when
/// (milliseconds since the epoch; a handwriting reader uses the timing).
class InkPoint {
  const InkPoint(this.x, this.y, this.t);

  final double x;
  final double y;
  final int t;
}

/// One stroke: the pen down, moved and up.
class InkStroke {
  const InkStroke(this.points);

  final List<InkPoint> points;
}

/// The box around [strokes]; null without a point.
Rectangle<double>? inkBounds(Iterable<InkStroke> strokes) {
  double? left, top, right, bottom;
  for (final stroke in strokes) {
    for (final p in stroke.points) {
      left = left == null ? p.x : min(left, p.x);
      right = right == null ? p.x : max(right, p.x);
      top = top == null ? p.y : min(top, p.y);
      bottom = bottom == null ? p.y : max(bottom, p.y);
    }
  }
  if (left == null) return null;
  return Rectangle<double>(left, top!, right! - left, bottom! - top);
}
