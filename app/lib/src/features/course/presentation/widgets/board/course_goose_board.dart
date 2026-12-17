import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_trail_painter.dart';

/// The goose board of one CEFR level: a trail down the page through its stops, category stops
/// with practice stops between them.
class CourseGooseBoard extends StatelessWidget {
  const CourseGooseBoard({
    super.key,
    required this.stops,
    required this.onOpen,
    this.onContinue,
    this.cefr,
    this.hereStopKey,
    this.newCount = 0,
    this.practiceCount = 0,
    this.isLocked,
  });

  /// The level's stops in path order.
  final List<CourseStop> stops;
  final ValueChanged<CourseStop> onOpen;
  final VoidCallback? onContinue;

  /// The level shown. Seeds the trail's jitter so A1 and A2 paths differ.
  final String? cefr;

  /// The stop to go to next, when it is on this level.
  final String? hereStopKey;

  /// How many cards the next New lesson brings.
  final int newCount;

  /// How many cards the practice lesson of the stop to go to next asks, when it is a practice stop.
  final int practiceCount;

  /// A stop after the one to go to next, waiting for it (none when null).
  final bool Function(CourseStop stop)? isLocked;

  /// The board's height at [width] for [stops].
  static double heightFor({
    required List<CourseStop> stops,
    required String? cefr,
    required double width,
  }) {
    final height = _track(stops, cefr, width).size.height;
    return height <= 0 ? 48.0 : height;
  }

  /// Where the stop [stopKey] sits on the board at [width], from its top-left; null when it is
  /// not on it.
  static Offset? stopCenter({
    required List<CourseStop> stops,
    required String? cefr,
    required double width,
    required String stopKey,
  }) {
    final index = stops.indexWhere((stop) => stop.key == stopKey);
    final steps = _track(stops, cefr, width).steps;
    return index < 0 || index >= steps.length ? null : steps[index];
  }

  static CourseGooseTrack _track(List<CourseStop> stops, String? cefr, double width) {
    return courseGooseTrack(
      count: stops.length,
      width: width,
      seed: Object.hashAll([cefr ?? '', for (final stop in stops) stop.cards.isEmpty ? 0 : stop.cards.first.id]),
      startOnLeft: courseGooseStartsOnLeft(cefr),
    );
  }

  /// A stop the road has passed: a done one (a learn stop with all its cards added, a practice
  /// stop with all of them practised).
  static bool _walked(CourseStop stop) => stop.isDone;

  /// Index into the track's path where the walked road ends: the last stop passed, or the end
  /// of the road once every stop is.
  int _travelledUntil(CourseGooseTrack track) {
    if (stops.isEmpty || track.path.isEmpty) return -1;
    if (stops.every(_walked)) return track.path.length - 1;
    var last = -1;
    for (var i = 0; i < stops.length; i++) {
      if (_walked(stops[i])) last = i;
    }
    if (last <= 0 || last >= track.steps.length) return -1;
    final target = track.steps[last];
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < track.path.length; i++) {
      final distance = (track.path[i] - target).distanceSquared;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final track = _track(stops, cefr, constraints.maxWidth);
        final height = track.size.height <= 0 ? 48.0 : track.size.height;
        return SizedBox(
          width: track.size.width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: CourseGooseTrailPainter(
                    points: track.path,
                    travelledUntil: _travelledUntil(track),
                    brightness: Theme.of(context).brightness,
                  ),
                ),
              ),
              for (int i = 0; i < stops.length; i++)
                CourseGooseStep(
                  key: ValueKey<String>(stops[i].key),
                  stop: stops[i],
                  center: i < track.steps.length ? track.steps[i] : Offset.zero,
                  boardWidth: track.size.width,
                  isHere: stops[i].key == hereStopKey,
                  locked: isLocked?.call(stops[i]) ?? false,
                  newCount: newCount,
                  practiceCount: practiceCount,
                  onOpen: onOpen,
                  onContinue: onContinue,
                ),
            ],
          ),
        );
      },
    );
  }
}
