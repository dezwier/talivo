import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_cefr.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';

class CourseGoosePathBackground extends StatelessWidget {
  const CourseGoosePathBackground({
    super.key,
    this.cefr,
    this.opacity = 0.38,
  });

  final String? cefr;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _panorama(),
          _CourseGoosePathScrim(dark: dark),
        ],
      ),
    );
  }

  Widget _panorama() {
    return Opacity(
      opacity: opacity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          if (width <= 0 || height <= 0) {
            return const SizedBox.shrink();
          }
          final panels = kCourseCefrOrder.length;
          final panoramaWidth = width * panels;
          final panoramaHeight = coursePathBackgroundPanoramaHeight(width);
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment(coursePathBackgroundAlignX(cefr), -1),
              minWidth: panoramaWidth,
              maxWidth: panoramaWidth,
              minHeight: panoramaHeight,
              maxHeight: panoramaHeight,
              child: Image.asset(
                kCoursePathBackground,
                width: panoramaWidth,
                height: panoramaHeight,
                fit: BoxFit.fill,
                alignment: Alignment.topLeft,
                filterQuality: FilterQuality.medium,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Light over the panorama: a clear band behind the level tabs and a soft
/// fall-off at the foot. Dark mode turns the dimmed painting to a teal dusk
/// instead of leaving it a muddy olive.
class _CourseGoosePathScrim extends StatelessWidget {
  const _CourseGoosePathScrim({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (dark)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x8C0C1A1C),
                  Color(0x330F2420),
                  Color(0x99091412)
                ],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.25,
              colors: [Color(0x00000000), Color(0x1F000000)],
              stops: [0.6, 1],
            ),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 96,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    surface.withValues(alpha: dark ? 0.55 : 0.6),
                    surface.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
