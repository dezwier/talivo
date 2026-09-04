import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// Hub + path skeleton shown while the Course tab loads. Same pulse as catalog.
class CourseLoadingPlaceholder extends StatelessWidget {
  const CourseLoadingPlaceholder({super.key});

  static const keyName = 'course-loading-placeholder';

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
                  learnPlaceholderBone(fill, width: 88, height: 22, radius: 99),
                  const SizedBox(height: 12),
                  learnPlaceholderBone(fill, width: 200, height: 20),
                  const SizedBox(height: 10),
                  learnPlaceholderBone(
                    fill,
                    width: double.infinity,
                    height: 10,
                  ),
                  const SizedBox(height: 16),
                  learnPlaceholderBone(
                    fill,
                    width: double.infinity,
                    height: 8,
                    radius: 4,
                  ),
                  const SizedBox(height: 16),
                  learnPlaceholderBone(
                    fill,
                    width: double.infinity,
                    height: 44,
                    radius: 12,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            pulsingHubCard(
              scheme: scheme,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      learnPlaceholderBone(
                        fill,
                        width: 44,
                        height: 44,
                        radius: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            learnPlaceholderBone(
                              fill,
                              width: double.infinity,
                              height: 16,
                            ),
                            const SizedBox(height: 8),
                            learnPlaceholderBone(fill, width: 120, height: 10),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      learnPlaceholderBone(
                        fill,
                        width: 128,
                        height: 36,
                        radius: 12,
                      ),
                      const Spacer(),
                      learnPlaceholderBone(
                        fill,
                        width: 40,
                        height: 40,
                        radius: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            pulsingHubCard(
              scheme: scheme,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      learnPlaceholderBone(
                        fill,
                        width: 40,
                        height: 40,
                        radius: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            learnPlaceholderBone(fill, width: 88, height: 12),
                            const SizedBox(height: 6),
                            learnPlaceholderBone(fill, width: 56, height: 9),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: learnPlaceholderBone(
                          fill,
                          width: double.infinity,
                          height: 40,
                          radius: 12,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: learnPlaceholderBone(
                          fill,
                          width: double.infinity,
                          height: 40,
                          radius: 12,
                        ),
                      ),
                    ],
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
                  child: Row(
                    children: [
                      for (var i = 0; i < kCourseCefrOrder.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: learnPlaceholderBone(
                              fill,
                              width: double.infinity,
                              height: 32,
                              radius: 10,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, inner) {
                    final track = courseGooseTrack(
                      count: kCourseMaxCategorySteps,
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
