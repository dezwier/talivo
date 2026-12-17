import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_path_strip.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course hub's top card: the current stop with the stops around it, as tokens of the board
/// with their names, under "A1 · stop 4 of 9", and one button that starts the New lesson of the
/// current stop ([onLearn]); without a new card it is off and says why. A tap elsewhere on the
/// card opens the whole board ([onTap]).
class CoursePathStrip extends StatelessWidget {
  const CoursePathStrip({
    super.key,
    required this.window,
    required this.isLocked,
    required this.counts,
    this.onTap,
    this.onLearn,
    this.starting = false,
    this.refreshing = false,
  });

  final CourseStripWindow window;
  final bool Function(CourseStop stop) isLocked;

  /// The board's lesson counts: what New brings, or why it brings nothing.
  final CourseLessonCounts counts;

  final VoidCallback? onTap;

  /// Null: no lesson can start (signed out, a lesson on screen).
  final VoidCallback? onLearn;

  /// The New lesson's cards are loading.
  final bool starting;

  /// The board reloads after a lesson: New stays on until it knows.
  final bool refreshing;

  static const stripKey = 'course-path-strip';
  static const learnKey = 'course-path-learn';

  static String stopKey(String stopKey) => 'course-strip-stop-$stopKey';

  /// The card's height, for the hub's loading skeleton.
  static const height = 198.3;

  static const _stopSize = 40.0;
  static const _hereSize = 52.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final w = window.window;
    final canLearn = onLearn != null && (counts.canLearn || refreshing);
    final enabled = canLearn && !starting;
    final label = switch (counts.newBlocked) {
      _ when counts.canLearn => l10n.learnHubLearnNewTitle(counts.newCardIds.length),
      CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
      CourseNewBlocked.allInDeck => l10n.courseLessonNewAllInDeck,
      null => l10n.learnHubStartLearn,
    };
    return LearnHubPathStrip(
      key: const ValueKey<String>(stripKey),
      label: l10n.courseStripStop(window.cefr, w.position, w.total),
      labels: [for (final stop in w.items) courseStopLabel(stop, l10n)],
      hereIndex: w.hereIndex,
      stopHeight: _hereSize,
      onTap: onTap,
      action: CourseHubCtaButton(
        buttonKey: const ValueKey<String>(learnKey),
        label: label,
        accent: courseHubAccent(LearnHubActionButton.learnTint, enabled: enabled || starting, scheme: scheme),
        enabled: enabled,
        isStarting: starting,
        onPressed: enabled ? onLearn : null,
        expanded: true,
      ),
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
