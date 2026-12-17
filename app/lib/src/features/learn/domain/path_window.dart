import 'dart:math';

/// A short stretch of a learning path, around the stop to do next: what a strip shows instead of
/// the whole path. Works for any kind of stop.
class PathWindow<T> {
  const PathWindow({required this.items, required this.hereIndex, required this.position, required this.total});

  /// The stops shown, in path order.
  final List<T> items;

  /// The stop to do next in [items]; -1 when there is none (the path is done).
  final int hereIndex;

  /// The place (from 1) of the stop to do next on the whole path; when the path is done, of the
  /// last stop done.
  final int position;

  /// The stops on the whole path.
  final int total;
}

/// [reach] stops on each side of [here] (an index in [stops]), shifted at an end of the path so
/// the window keeps `2 * reach + 1` stops while the path has them. With no [here] (the path is
/// done), the stops up to [doneThrough], the last one done (by default the path's last: stops
/// after it are not there yet).
PathWindow<T> pathWindowOf<T>(List<T> stops, {required int? here, int? doneThrough, int reach = 2}) {
  final size = 2 * reach + 1;
  final n = stops.length;
  final at = here != null && here >= 0 && here < n ? here : null;
  final last = doneThrough != null && doneThrough >= 0 && doneThrough < n ? doneThrough : n - 1;
  final start = at == null ? max(0, last + 1 - size) : min(max(0, at - reach), max(0, n - size));
  final end = min(n, start + size);
  return PathWindow(
    items: stops.sublist(start, end),
    hereIndex: at == null ? -1 : at - start,
    position: at == null ? last + 1 : at + 1,
    total: n,
  );
}
