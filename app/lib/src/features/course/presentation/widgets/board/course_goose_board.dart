import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_trail_painter.dart';

/// The goose board of one CEFR level: a trail down the page with one square per theory card.
class CourseGooseBoard extends StatelessWidget {
  const CourseGooseBoard({
    super.key,
    required this.steps,
    required this.onOpen,
    this.onContinue,
    this.cefr,
    this.hereStepId,
  });

  /// The level's squares in course order.
  final List<CourseStep> steps;
  final ValueChanged<CourseStep> onOpen;
  final VoidCallback? onContinue;

  /// The level shown. Seeds the trail's jitter so A1 and A2 paths differ.
  final String? cefr;

  /// The square to go to next, when it is on this level.
  final int? hereStepId;

  /// The board's height at [width] for [steps].
  static double heightFor({
    required List<CourseStep> steps,
    required String? cefr,
    required double width,
  }) {
    final height = _track(steps, cefr, width).size.height;
    return height <= 0 ? 48.0 : height;
  }

  static CourseGooseTrack _track(List<CourseStep> steps, String? cefr, double width) {
    return courseGooseTrack(
      count: steps.length,
      width: width,
      seed: Object.hashAll([cefr ?? '', for (final step in steps) step.id]),
      startOnLeft: courseGooseStartsOnLeft(cefr),
    );
  }

  /// Index into the track's path where the walked road ends: the last square in the deck (or
  /// learned), or the end of the road once every square is.
  int _travelledUntil(CourseGooseTrack track) {
    if (steps.isEmpty || track.path.isEmpty) return -1;
    bool walked(CourseStep step) {
      final state = courseStepState(step);
      return state != CourseStepState.fresh && state != CourseStepState.comingSoon;
    }

    if (steps.every(walked)) return track.path.length - 1;
    var last = -1;
    for (var i = 0; i < steps.length; i++) {
      if (walked(steps[i])) last = i;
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
        final track = _track(steps, cefr, constraints.maxWidth);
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
              for (int i = 0; i < steps.length; i++)
                CourseGooseStep(
                  key: ValueKey<int>(steps[i].id),
                  step: steps[i],
                  center: i < track.steps.length ? track.steps[i] : Offset.zero,
                  boardWidth: track.size.width,
                  isHere: steps[i].id == hereStepId,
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
