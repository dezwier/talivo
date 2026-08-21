import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_step.dart';

class CourseGooseBoard extends StatelessWidget {
  static const backgroundAsset = 'assets/images/course_path_background.jpg';

  const CourseGooseBoard({
    super.key,
    required this.steps,
    required this.locked,
    required this.isCurrentLevel,
    this.currentCategoryKey,
    this.selectedFeatureId,
    required this.onOpen,
    this.onLockedTap,
  });

  final List<CourseCategoryStep> steps;
  final bool locked;
  final bool isCurrentLevel;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    return _CourseGoosePathView(
      steps: steps,
      locked: locked,
      isCurrentLevel: isCurrentLevel,
      currentCategoryKey: currentCategoryKey,
      selectedFeatureId: selectedFeatureId,
      onOpen: onOpen,
      onLockedTap: onLockedTap,
    );
  }
}

class _CourseGoosePathView extends StatelessWidget {
  const _CourseGoosePathView({
    required this.steps,
    required this.locked,
    required this.isCurrentLevel,
    required this.currentCategoryKey,
    required this.selectedFeatureId,
    required this.onOpen,
    required this.onLockedTap,
  });

  final List<CourseCategoryStep> steps;
  final bool locked;
  final bool isCurrentLevel;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final track = courseGooseTrack(
          count: steps.length,
          width: width,
        );
        final contentSize = track.size;
        final viewportHeight = contentSize.height <= 0
            ? 48.0
            : contentSize.height < kCourseGooseMaxViewportHeight
                ? contentSize.height
                : kCourseGooseMaxViewportHeight;
        final board = SizedBox(
          width: contentSize.width,
          height: contentSize.height,
          child: _CourseGooseStepsLayer(
            steps: steps,
            track: track,
            locked: locked,
            isCurrentLevel: isCurrentLevel,
            currentCategoryKey: currentCategoryKey,
            selectedFeatureId: selectedFeatureId,
            onOpen: onOpen,
            onLockedTap: onLockedTap,
          ),
        );
        return SizedBox(
          height: viewportHeight,
          child: contentSize.height > viewportHeight
              ? SingleChildScrollView(child: board)
              : board,
        );
      },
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
    required this.onLockedTap,
  });

  final List<CourseCategoryStep> steps;
  final CourseGooseTrack track;
  final bool locked;
  final bool isCurrentLevel;
  final String? currentCategoryKey;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final currentIndex = currentCategoryKey == null
        ? -1
        : steps.indexWhere((s) => s.categoryKey == currentCategoryKey);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _CourseGoosePathPainter(points: track.path),
          ),
        ),
        for (int i = 0; i < steps.length; i++)
          CourseGooseStep(
            step: steps[i],
            center: i < track.steps.length ? track.steps[i] : Offset.zero,
            boardWidth: track.size.width,
            locked: locked,
            faded: locked ||
                (isCurrentLevel &&
                    currentIndex >= 0 &&
                    i > currentIndex &&
                    !steps[i].isComplete),
            isHere: isCurrentLevel &&
                !locked &&
                currentCategoryKey == steps[i].categoryKey,
            isSelected: steps[i].containsFeatureId(selectedFeatureId),
            selectedFeatureId: selectedFeatureId,
            onOpen: onOpen,
            onLockedTap: onLockedTap,
          ),
      ],
    );
  }
}

class _CourseGoosePathPainter extends CustomPainter {
  const _CourseGoosePathPainter({required this.points});

  final List<Offset> points;

  static const _fillWidth = 12.0;
  static const _edgeWidth = 1.05;

  Path _smoothedPath() {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = _smoothedPath();
    final bounds = path.getBounds().inflate(_fillWidth);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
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
    return oldDelegate.points != points;
  }
}
