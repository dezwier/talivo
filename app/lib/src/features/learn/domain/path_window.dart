import 'dart:math';

/// A short stretch of a learning path, around the stop to do next: what a strip shows instead of
/// the whole path. Works for any kind of stop.
class PathWindow<T> {
  const PathWindow({required this.items, required this.hereIndex, required this.position, required this.total});

  /// The stops shown, in path order.
  final List<T> items;

  /// The stop to do next in [items]; -1 when there is none (the path is done).
  final int hereIndex;

  /// The place (from 1) of the stop to do next on the whole path; [total] when the path is done.
  final int position;

  /// The stops on the whole path.
  final int total;
}

/// [reach] stops on each side of [here] (an index in [stops]), shifted at an end of the path so
/// the window keeps `2 * reach + 1` stops while the path has them. With no [here] (the path is
/// done), its last stops.
PathWindow<T> pathWindowOf<T>(List<T> stops, {required int? here, int reach = 2}) {
  final size = 2 * reach + 1;
  final n = stops.length;
  final at = here != null && here >= 0 && here < n ? here : null;
  final start = at == null ? max(0, n - size) : min(max(0, at - reach), max(0, n - size));
  final end = min(n, start + size);
  return PathWindow(
    items: stops.sublist(start, end),
    hereIndex: at == null ? -1 : at - start,
    position: at == null ? n : at + 1,
    total: n,
  );
}
