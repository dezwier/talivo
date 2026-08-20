import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class CourseGooseBoard extends StatelessWidget {
  static const _backgroundAsset = 'assets/images/learn_hub_background.png';

  const CourseGooseBoard({
    super.key,
    required this.features,
    required this.locked,
    required this.isCurrentLevel,
    this.currentFeatureId,
    this.selectedFeatureId,
    this.nextCefr,
    required this.onOpen,
    this.onLockedTap,
    this.onNextLevelLockedTap,
  });

  final List<GrammarCatalogFeature> features;
  final bool locked;
  final bool isCurrentLevel;
  final int? currentFeatureId;
  final int? selectedFeatureId;
  final String? nextCefr;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;
  final VoidCallback? onNextLevelLockedTap;

  @override
  Widget build(BuildContext context) {
    final legend = courseLegendCategories(features);

    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.22,
              child: Transform.scale(
                scale: 1.12,
                alignment: const Alignment(0.0, -0.55),
                child: Image.asset(
                  _backgroundAsset,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0.0, -0.55),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                child: _CourseGoosePathView(
                  features: features,
                  locked: locked,
                  isCurrentLevel: isCurrentLevel,
                  currentFeatureId: currentFeatureId,
                  selectedFeatureId: selectedFeatureId,
                  nextCefr: nextCefr,
                  onOpen: onOpen,
                  onLockedTap: onLockedTap,
                  onNextLevelLockedTap: onNextLevelLockedTap,
                ),
              ),
              if (legend.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: _CourseCategoryLegend(categories: legend),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CourseGoosePathView extends StatelessWidget {
  const _CourseGoosePathView({
    required this.features,
    required this.locked,
    required this.isCurrentLevel,
    required this.currentFeatureId,
    required this.selectedFeatureId,
    required this.nextCefr,
    required this.onOpen,
    required this.onLockedTap,
    required this.onNextLevelLockedTap,
  });

  final List<GrammarCatalogFeature> features;
  final bool locked;
  final bool isCurrentLevel;
  final int? currentFeatureId;
  final int? selectedFeatureId;
  final String? nextCefr;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;
  final VoidCallback? onNextLevelLockedTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final track = courseGooseTrack(
          count: features.length,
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
            features: features,
            track: track,
            locked: locked,
            isCurrentLevel: isCurrentLevel,
            currentFeatureId: currentFeatureId,
            selectedFeatureId: selectedFeatureId,
            nextCefr: nextCefr,
            onOpen: onOpen,
            onLockedTap: onLockedTap,
            onNextLevelLockedTap: onNextLevelLockedTap,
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
    required this.features,
    required this.track,
    required this.locked,
    required this.isCurrentLevel,
    required this.currentFeatureId,
    required this.selectedFeatureId,
    required this.nextCefr,
    required this.onOpen,
    required this.onLockedTap,
    required this.onNextLevelLockedTap,
  });

  final List<GrammarCatalogFeature> features;
  final CourseGooseTrack track;
  final bool locked;
  final bool isCurrentLevel;
  final int? currentFeatureId;
  final int? selectedFeatureId;
  final String? nextCefr;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;
  final VoidCallback? onNextLevelLockedTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentIndex = currentFeatureId == null
        ? -1
        : features.indexWhere((f) => f.id == currentFeatureId);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _CourseGoosePathPainter(
              points: track.path,
              fillColor: Color.lerp(colorScheme.surface, Colors.white, 0.7)!
                  .withValues(alpha: 0.04),
              edgeColor: colorScheme.onSurface.withValues(alpha: 0.12),
            ),
          ),
        ),
        for (int i = 0; i < features.length; i++)
          _CourseGooseStep(
            feature: features[i],
            stepNumber: i + 1,
            center: i < track.steps.length ? track.steps[i] : Offset.zero,
            locked: locked,
            faded: locked ||
                (isCurrentLevel &&
                    currentIndex >= 0 &&
                    i > currentIndex &&
                    !features[i].articleRead),
            isHere:
                isCurrentLevel && !locked && currentFeatureId == features[i].id,
            isSelected: selectedFeatureId == features[i].id,
            onOpen: onOpen,
            onLockedTap: onLockedTap,
          ),
        if (features.isNotEmpty && track.steps.length > features.length)
          _CourseGooseLevelStep(
            cefr: nextCefr,
            center: track.steps.last,
            locked: locked || features.any((f) => !f.articleRead),
            onLockedTap: onNextLevelLockedTap,
          ),
      ],
    );
  }
}

class _CourseGoosePathPainter extends CustomPainter {
  const _CourseGoosePathPainter({
    required this.points,
    required this.fillColor,
    required this.edgeColor,
  });

  final List<Offset> points;
  final Color fillColor;
  final Color edgeColor;

  static const _fillWidth = 13.0;
  static const _edgeWidth = 0.9;

  Path _smoothedPath() {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    if (points.length == 2) {
      path.lineTo(points.last.dx, points.last.dy);
      return path;
    }
    for (int i = 1; i < points.length - 1; i++) {
      final mid = Offset.lerp(points[i], points[i + 1], 0.5)!;
      path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = _smoothedPath();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      path,
      stroke
        ..color = edgeColor
        ..strokeWidth = _fillWidth + 2 * _edgeWidth,
    );
    canvas.drawPath(
      path,
      stroke
        ..color = fillColor
        ..strokeWidth = _fillWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _CourseGoosePathPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.edgeColor != edgeColor;
  }
}

class _CourseGooseStep extends StatelessWidget {
  const _CourseGooseStep({
    required this.feature,
    required this.stepNumber,
    required this.center,
    required this.locked,
    required this.faded,
    required this.isHere,
    required this.isSelected,
    required this.onOpen,
    required this.onLockedTap,
  });

  final GrammarCatalogFeature feature;
  final int stepNumber;
  final Offset center;
  final bool locked;
  final bool faded;
  final bool isHere;
  final bool isSelected;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  static Color _wash(Color color, Color toward, double amount) {
    return Color.lerp(color, toward, amount)!;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final category = grammarCatalogCategoryFromFeatureName(feature.name);
    final baseFill = grammarCatalogCategoryPastelBg(category, colorScheme);
    final washToward = Color.lerp(colorScheme.surface, Colors.white, 0.35)!;
    final fill = faded ? _wash(baseFill, washToward, 0.72) : baseFill;
    final onFill = grammarCatalogOnPastelBg(baseFill, colorScheme);
    final size = isHere ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
    final highlight = Color.lerp(fill, Colors.white, faded ? 0.08 : 0.22)!;
    final shade = Color.lerp(fill, Colors.black, faded ? 0.03 : 0.07)!;
    final Color ring;
    final double ringWidth;
    if (isHere) {
      ring = kCourseGooseCurrentGold;
      ringWidth = 2;
    } else if (isSelected) {
      ring = colorScheme.primary.withValues(alpha: faded ? 0.28 : 0.55);
      ringWidth = 0.9;
    } else {
      ring = Color.lerp(fill, faded ? washToward : Colors.white, 0.28)!;
      ringWidth = 0.9;
    }
    final numberColor = faded
        ? onFill.withValues(alpha: 0.28)
        : onFill.withValues(alpha: isHere ? 0.78 : 0.52);

    return Positioned(
      left: center.dx - size / 2,
      top: center.dy - size / 2,
      child: Tooltip(
        message: feature.articleTitle,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey<String>('course-step-${feature.id}'),
            onTap: locked ? onLockedTap : () => onOpen(feature),
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [highlight, fill, shade],
                  stops: const [0.0, 0.55, 1.0],
                ),
                border: Border.all(color: ring, width: ringWidth),
                boxShadow: faded
                    ? const []
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.10),
                          blurRadius: 3,
                          offset: const Offset(0, 1.5),
                        ),
                        if (isHere)
                          BoxShadow(
                            color: kCourseGooseCurrentGold.withValues(
                              alpha: 0.28,
                            ),
                            blurRadius: 5,
                          ),
                      ],
              ),
              child: Text(
                '$stepNumber',
                style: TextStyle(
                  fontSize: stepNumber >= 10 ? size * 0.32 : size * 0.4,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: numberColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseGooseLevelStep extends StatelessWidget {
  const _CourseGooseLevelStep({
    required this.cefr,
    required this.center,
    required this.locked,
    required this.onLockedTap,
  });

  final String? cefr;
  final Offset center;
  final bool locked;
  final VoidCallback? onLockedTap;

  static Color _wash(Color color, Color toward, double amount) {
    return Color.lerp(color, toward, amount)!;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final faded = locked;
    final label = cefr ?? '';
    final baseFill = grammarCatalogCefrPastelBg(cefr ?? 'C2', colorScheme);
    final washToward = Color.lerp(colorScheme.surface, Colors.white, 0.35)!;
    final fill = faded ? _wash(baseFill, washToward, 0.72) : baseFill;
    final onFill = grammarCatalogOnPastelBg(baseFill, colorScheme);
    const size = kCourseGooseCenterStepSize;
    final highlight = Color.lerp(fill, Colors.white, faded ? 0.08 : 0.22)!;
    final shade = Color.lerp(fill, Colors.black, faded ? 0.03 : 0.07)!;
    final labelColor =
        faded ? onFill.withValues(alpha: 0.32) : onFill.withValues(alpha: 0.82);

    return Positioned(
      left: center.dx - size / 2,
      top: center.dy - size / 2,
      child: Tooltip(
        message: label.isEmpty ? 'C2' : label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('course-level-step'),
            onTap: locked ? onLockedTap : null,
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [highlight, fill, shade],
                  stops: const [0.0, 0.55, 1.0],
                ),
                border: Border.all(
                  color: Color.lerp(
                      fill, faded ? washToward : Colors.white, 0.28)!,
                  width: 0.9,
                ),
                boxShadow: faded
                    ? const []
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.10),
                          blurRadius: 3,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
              ),
              child: label.isEmpty
                  ? Icon(
                      Icons.check_rounded,
                      size: size * 0.52,
                      color: faded ? labelColor : kCourseGooseReadSage,
                    )
                  : Text(
                      label,
                      style: TextStyle(
                        fontSize: size * 0.34,
                        fontWeight: FontWeight.w800,
                        height: 1,
                        color: labelColor,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseCategoryLegend extends StatelessWidget {
  const _CourseCategoryLegend({required this.categories});

  final List<String> categories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      runAlignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 4,
      children: [
        for (final category in categories)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: grammarCatalogCategoryPastelBg(category, colorScheme),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                category,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
