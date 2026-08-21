import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';

/// Path-card skeleton shown while the Course tab loads. Same pulse as catalog.
class CourseLoadingPlaceholder extends StatelessWidget {
  const CourseLoadingPlaceholder({super.key});

  static const keyName = 'course-loading-placeholder';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final fillHeight = constraints.hasBoundedHeight &&
                constraints.maxHeight.isFinite &&
                constraints.maxHeight > 0;
            return Container(
              key: const ValueKey<String>(keyName),
              height: fillHeight ? constraints.maxHeight : null,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.2),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.24,
                      child: Image.asset(
                        CourseGooseBoard.backgroundAsset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.0, -0.2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            for (var i = 0; i < kCourseCefrOrder.length; i++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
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
                        const SizedBox(height: 18),
                        Builder(
                          builder: (context) {
                            final path = LayoutBuilder(
                              builder: (context, inner) {
                                final track = courseGooseTrack(
                                  count: kCourseMaxCategorySteps,
                                  width: inner.maxWidth,
                                  seed: 1,
                                );
                                final bones = SizedBox(
                                  width: track.size.width,
                                  height: track.size.height,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      for (int i = 0;
                                          i < track.steps.length;
                                          i++)
                                        ..._stepBones(
                                          center: track.steps[i],
                                          fill: fill,
                                          isHere: i == 0,
                                        ),
                                    ],
                                  ),
                                );
                                return CourseGooseEdgeFade(
                                  child: SingleChildScrollView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    child: bones,
                                  ),
                                );
                              },
                            );
                            if (!fillHeight) return path;
                            return Expanded(child: path);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _stepBones({
    required Offset center,
    required Color fill,
    required bool isHere,
  }) {
    final size =
        isHere ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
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
