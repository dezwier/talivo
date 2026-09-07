import 'package:archipelago/src/features/learn/domain/course_cefr.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_step.dart';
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
    return IgnorePointer(
      child: Opacity(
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
      ),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _CourseGoosePathPainter(
              points: track.path,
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

class _CourseGoosePathPainter extends CustomPainter {
  const _CourseGoosePathPainter({
    required this.points,
    required this.brightness,
  });

  final List<Offset> points;
  final Brightness brightness;

  static const _fillWidth = 12.0;
  static const _edgeWidth = 1.05;

  Path _smoothedPath() {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }

  /// Pale stone the track is laid in on the dark board.
  ///
  /// The light-mode gradient is muted and part-transparent because it sits on
  /// a bright photo. Dark mode dims that photo to a mid tone, which leaves the
  /// same gradient reading as one more dark shape, so the stone is lifted and
  /// made opaque instead.
  static const _darkStoneTop = Color(0xFFC2D4BA);
  static const _darkStoneBottom = Color(0xFFC7CAC5);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = _smoothedPath();
    final bounds = path.getBounds().inflate(_fillWidth);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (brightness == Brightness.dark) {
      // No rim: any edge drawn around the lifted stone reads as an outline on
      // the dark board. A blurred pass in the stone's own colour feathers the
      // sides instead, so the track separates without a drawn border.
      canvas.drawPath(
        path,
        stroke
          ..color = _darkStoneTop.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5)
          ..strokeWidth = _fillWidth + 5,
      );
      canvas.drawPath(
        path,
        stroke
          ..maskFilter = null
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_darkStoneTop, _darkStoneBottom],
          ).createShader(bounds)
          ..strokeWidth = _fillWidth,
      );
      return;
    }

    canvas.drawPath(
      path,
      stroke
        ..color = const Color(0xFF7A847A).withValues(alpha: 0.28)
        ..strokeWidth = _fillWidth + 2 * _edgeWidth,
    );
    canvas.drawPath(
      path,
      stroke
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            kCourseGoosePathGreen.withValues(alpha: 0.78),
            kCourseGoosePathGrey.withValues(alpha: 0.68),
          ],
        ).createShader(bounds)
        ..strokeWidth = _fillWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _CourseGoosePathPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.brightness != brightness;
  }
}
