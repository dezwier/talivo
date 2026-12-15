import 'package:archipelago/src/features/learn/domain/course_cefr.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_step.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_trail_painter.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseGooseBoard extends StatelessWidget {
  const CourseGooseBoard({
    super.key,
    required this.steps,
    required this.locked,
    required this.isCurrentLevel,
    this.cefr,
    this.currentCategoryKey,
    this.selectedFeatureId,
    required this.onOpen,
    this.onOpenPractice,
    this.onLockedTap,
    this.tapNotice,
  });

  final List<CourseCategoryStep> steps;
  final bool locked;
  final bool isCurrentLevel;

  /// Selected CEFR tab. Seeds x jitter so A1 and A2 paths differ even with the same categories.
  final String? cefr;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final ValueChanged<CourseCategoryStep>? onOpenPractice;
  final ValueChanged<BuildContext>? onLockedTap;
  final String? tapNotice;

  @override
  Widget build(BuildContext context) {
    return _CourseGoosePathView(
      steps: steps,
      locked: locked,
      isCurrentLevel: isCurrentLevel,
      cefr: cefr,
      currentCategoryKey: currentCategoryKey,
      selectedFeatureId: selectedFeatureId,
      onOpen: onOpen,
      onOpenPractice: onOpenPractice,
      onLockedTap: onLockedTap,
      tapNotice: tapNotice,
    );
  }
}

class _CourseGoosePathView extends StatelessWidget {
  const _CourseGoosePathView({
    required this.steps,
    required this.locked,
    required this.isCurrentLevel,
    required this.cefr,
    required this.currentCategoryKey,
    required this.selectedFeatureId,
    required this.onOpen,
    this.onOpenPractice,
    required this.onLockedTap,
    this.tapNotice,
  });

  final List<CourseCategoryStep> steps;
  final bool locked;
  final bool isCurrentLevel;
  final String? cefr;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final ValueChanged<CourseCategoryStep>? onOpenPractice;
  final ValueChanged<BuildContext>? onLockedTap;
  final String? tapNotice;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final track = courseGooseTrack(
          count: steps.length,
          width: width,
          seed: Object.hashAll([
            cefr ?? '',
            for (final step in steps) step.categoryKey,
          ]),
          startOnLeft: courseGooseStartsOnLeft(cefr),
        );
        final contentSize = track.size;
        final height = contentSize.height <= 0 ? 48.0 : contentSize.height;
        return SizedBox(
          width: contentSize.width,
          height: height,
          child: _CourseGooseStepsLayer(
            steps: steps,
            track: track,
            locked: locked,
            isCurrentLevel: isCurrentLevel,
            currentCategoryKey: currentCategoryKey,
            selectedFeatureId: selectedFeatureId,
            onOpen: onOpen,
            onOpenPractice: onOpenPractice,
            onLockedTap: onLockedTap,
            tapNotice: tapNotice,
          ),
        );
      },
    );
  }
}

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

class _CourseGooseStepsLayer extends StatelessWidget {
  const _CourseGooseStepsLayer({
    required this.steps,
    required this.track,
    required this.locked,
    required this.isCurrentLevel,
    required this.currentCategoryKey,
    required this.selectedFeatureId,
    required this.onOpen,
    this.onOpenPractice,
    required this.onLockedTap,
    this.tapNotice,
  });

  final List<CourseCategoryStep> steps;
  final CourseGooseTrack track;
  final bool locked;
  final bool isCurrentLevel;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final ValueChanged<CourseCategoryStep>? onOpenPractice;
  final ValueChanged<BuildContext>? onLockedTap;
  final String? tapNotice;

  /// Index into the track's path where the walked road ends: the last open
  /// step, or the end of the road once every step is done.
  int _travelledUntil() {
    if (locked || steps.isEmpty || track.path.isEmpty) return -1;
    if (steps.every((step) => step.isComplete)) return track.path.length - 1;
    var last = 0;
    for (var i = 0; i < steps.length; i++) {
      if (courseStepIsOpen(steps, i)) last = i;
    }
    if (last == 0 || last >= track.steps.length) return -1;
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
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: CourseGooseTrailPainter(
              points: track.path,
              travelledUntil: _travelledUntil(),
              brightness: Theme.of(context).brightness,
            ),
          ),
        ),
        for (int i = 0; i < steps.length; i++)
          CourseGooseStep(
            step: steps[i],
            center: i < track.steps.length ? track.steps[i] : Offset.zero,
            boardWidth: track.size.width,
            locked: locked || !courseStepIsOpen(steps, i),
            faded: locked || !courseStepIsOpen(steps, i),
            isHere: isCurrentLevel &&
                !locked &&
                currentCategoryKey == steps[i].categoryKey,
            isSelected: steps[i].containsFeatureId(selectedFeatureId),
            selectedFeatureId: selectedFeatureId,
            lockedHint: locked || !courseStepIsOpen(steps, i)
                ? l10n.courseLocked
                : null,
            tapNotice: tapNotice,
            onOpen: onOpen,
            onOpenPractice: onOpenPractice,
            onLockedTap: onLockedTap,
          ),
      ],
    );
  }
}
