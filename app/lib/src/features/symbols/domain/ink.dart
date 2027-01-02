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
