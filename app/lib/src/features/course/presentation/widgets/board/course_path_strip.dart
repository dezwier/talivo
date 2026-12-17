import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_path_strip.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course hub's piece of the goose board: the current stop with the stops around it, as
/// tokens of the board with their names, under "A1 · stop 4 of 9". A tap opens the whole board
/// ([onTap]).
class CoursePathStrip extends StatelessWidget {
  const CoursePathStrip({super.key, required this.window, required this.isLocked, this.onTap});

  final CourseStripWindow window;
  final bool Function(CourseStop stop) isLocked;
  final VoidCallback? onTap;

  static const stripKey = 'course-path-strip';

  static String stopKey(String stopKey) => 'course-strip-stop-$stopKey';

  /// The strip's height, for the hub's loading skeleton.
  static const height = 136.3;

  static const _stopSize = 40.0;
  static const _hereSize = 52.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final w = window.window;
    return LearnHubPathStrip(
      key: const ValueKey<String>(stripKey),
      label: l10n.courseStripStop(window.cefr, w.position, w.total),
      labels: [for (final stop in w.items) courseStopLabel(stop, l10n)],
      hereIndex: w.hereIndex,
      stopHeight: _hereSize,
      onTap: onTap,
      stops: [
        for (final (i, stop) in w.items.indexed)
          CourseGooseStopToken(
            key: ValueKey<String>(stopKey(stop.key)),
            stop: stop,
            isHere: i == w.hereIndex,
            locked: isLocked(stop),
            size: i == w.hereIndex ? _hereSize : _stopSize,
          ),
      ],
    );
  }
}
