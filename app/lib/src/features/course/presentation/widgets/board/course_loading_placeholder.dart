import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_background.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// The Course tab's skeleton while the board loads, at the size of what replaces it: the Review
/// card, the path title and the path card with a level's first squares. Same pulse as the Learn
/// hub; no spinner.
class CourseLoadingPlaceholder extends StatelessWidget {
  const CourseLoadingPlaceholder({super.key});

  static const keyName = 'course-loading-placeholder';

  /// Squares drawn on the skeleton's path.
  static const stepCount = 7;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        return Column(
          key: const ValueKey<String>(keyName),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pulsingHubCard(
              scheme: scheme,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  learnPlaceholderBone(fill, width: 96, height: 20),
                  const SizedBox(height: 8),
                  learnPlaceholderBone(fill, width: 160, height: 14),
                  const SizedBox(height: 14),
                  learnPlaceholderBone(
                    fill,
                    width: double.infinity,
                    height: CourseHubCtaButton.compactHeight,
                    radius: 12,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: learnPlaceholderBone(fill, width: 72, height: 12),
              ),
            ),
            _pathCard(scheme, fill),
          ],
        );
      },
    );
  }

  Widget _pathCard(ColorScheme scheme, Color fill) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
        boxShadow: LearnHubTileChrome.shadow,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          border: Border.all(
            color: scheme.outline.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: CourseGoosePathBackground()),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                  // One bar, the size of the level tabs' frosted track.
                  child: learnPlaceholderBone(
                    fill,
                    width: double.infinity,
                    height: 36,
                    radius: 13,
                  ),
                ),
                LayoutBuilder(
                  builder: (context, inner) {
                    final track = courseGooseTrack(
                      count: stepCount,
                      width: inner.maxWidth,
                      seed: 1,
                    );
                    return SizedBox(
                      width: track.size.width,
                      height: track.size.height,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (int i = 0; i < track.steps.length; i++)
                            ..._stepBones(
                              center: track.steps[i],
                              fill: fill,
                              isHere: i == 0,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepBones({
    required Offset center,
    required Color fill,
    required bool isHere,
  }) {
    final size = isHere ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
    const labelWidth = 80.0;
    return [
      Positioned(
        left: center.dx - size / 2,
        top: center.dy - size / 2,
        child: learnPlaceholderBone(
          fill,
          width: size,
          height: size,
          radius: size / 2,
        ),
      ),
      Positioned(
        left: center.dx - labelWidth / 2,
        top: center.dy + size / 2 - 10,
        child: learnPlaceholderBone(
          fill,
          width: labelWidth,
          height: 22,
          radius: 999,
        ),
      ),
    ];
  }
}
