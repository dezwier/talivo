import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_category_labels.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseGooseStep extends StatefulWidget {
  const CourseGooseStep({
    super.key,
    required this.step,
    required this.center,
    required this.boardWidth,
    required this.locked,
    required this.faded,
    required this.isHere,
    required this.isSelected,
    required this.selectedFeatureId,
    required this.onOpen,
    required this.onLockedTap,
  });

  final CourseCategoryStep step;
  final Offset center;
  final double boardWidth;
  final bool locked;
  final bool faded;
  final bool isHere;
  final bool isSelected;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  static String stepKey(String categoryKey) =>
      'course-step-${categoryKey.replaceAll(' ', '-')}';

  static String labelKey(String categoryKey) =>
      'course-step-label-${categoryKey.replaceAll(' ', '-')}';

  @override
  State<CourseGooseStep> createState() => _CourseGooseStepState();
}

class _CourseGooseStepState extends State<CourseGooseStep> {
  OverlayEntry? _entry;

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  void _onContinueTap() {
    if (widget.locked) {
      widget.onLockedTap?.call();
      return;
    }
    widget.onOpen(widget.step.openFeature);
  }

  void _onNodeTap() {
    if (widget.locked) {
      widget.onLockedTap?.call();
      return;
    }
    _showArticlesOverlay();
  }

  void _onLabelTap() {
    if (widget.locked) {
      widget.onLockedTap?.call();
      return;
    }
    _showArticlesOverlay();
  }

  void _showArticlesOverlay() {
    if (_entry != null) {
      setState(_removeOverlay);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;
    final origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final top = origin.dy + widget.center.dy + 18;
    _entry = insertCourseListOverlay(
      context: context,
      top: top,
      onDismiss: () => setState(_removeOverlay),
      child: CourseArticleList(
        features: widget.step.items,
        selectedFeatureId: widget.selectedFeatureId,
        showReadCheck: true,
        onSelect: (feature) {
          setState(_removeOverlay);
          widget.onOpen(feature);
        },
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = courseCategoryAccessibleName(l10n, widget.step.categoryKey);
    final size =
        widget.isHere ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
    const labelMaxWidth = 108.0;
    const tuck = kCourseGooseContinueTuck;
    final nodeLeft = widget.center.dx - size / 2;
    final nodeTop = widget.center.dy - size / 2;
    final continueOnRight = widget.center.dx < widget.boardWidth / 2;
    final continueWidth = continueOnRight
        ? (widget.boardWidth - (widget.center.dx + size / 2 - tuck) - 10)
            .clamp(176.0, 236.0)
        : (widget.center.dx - size / 2 + tuck - 8).clamp(176.0, 236.0);
    final continueLeft = continueOnRight
        ? widget.center.dx + size / 2 - tuck
        : widget.center.dx - size / 2 - continueWidth + tuck;
    final labelLeft = (widget.center.dx - labelMaxWidth / 2)
        .clamp(4.0, math.max(4.0, widget.boardWidth - labelMaxWidth - 4))
        .toDouble();
    final nextTitle = widget.step.openFeature.displayTitle;
    final fill = _courseGooseStepFill(
      isHere: widget.isHere,
      isComplete: widget.step.isComplete,
      locked: widget.locked,
      faded: widget.faded,
    );
    final continueChip = widget.isHere && !widget.locked
        ? _ContinueChip(
            continueLabel: l10n.courseContinue,
            articleTitle: nextTitle,
            tuckedFromLeft: continueOnRight,
            onPressed: _onContinueTap,
          )
        : null;

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (continueChip != null)
            Positioned(
              left: continueLeft,
              top: nodeTop,
              height: size,
              width: continueWidth,
              child: OverflowBox(
                maxHeight: double.infinity,
                alignment: Alignment.centerLeft,
                child: continueChip,
              ),
            ),
          Positioned(
            left: nodeLeft,
            top: nodeTop,
            child: _StepNode(
              step: widget.step,
              label: label,
              size: size,
              fill: fill,
              locked: widget.locked,
              faded: widget.faded,
              isHere: widget.isHere,
              isSelected: widget.isSelected,
              onOpen: _onNodeTap,
              onLockedTap: widget.onLockedTap,
            ),
          ),
          Positioned(
            left: labelLeft,
            top: nodeTop + size - 10,
            width: labelMaxWidth,
            child: _StepLabelBadge(
              label: label,
              labelKey: CourseGooseStep.labelKey(widget.step.categoryKey),
              fill: fill,
              faded: widget.faded && !widget.isHere,
              onTap: _onLabelTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepNode extends StatelessWidget {
  const _StepNode({
    required this.step,
    required this.label,
    required this.size,
    required this.fill,
    required this.locked,
    required this.faded,
    required this.isHere,
    required this.isSelected,
    required this.onOpen,
    required this.onLockedTap,
  });

  final CourseCategoryStep step;
  final String label;
  final double size;
  final List<Color> fill;
  final bool locked;
  final bool faded;
  final bool isHere;
  final bool isSelected;
  final VoidCallback onOpen;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final icon = grammarCatalogCategoryIcon(step.categoryKey);
    final wash = faded && !isHere;
    final showCheck = step.isComplete && !locked && !isHere;

    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey<String>(CourseGooseStep.stepKey(step.categoryKey)),
            onTap: locked ? onLockedTap : onOpen,
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: fill,
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: wash ? 0.65 : 1),
                  width: isHere ? 3.2 : 2.6,
                ),
                boxShadow: wash
                    ? const []
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                        if (isHere)
                          BoxShadow(
                            color: kCourseGooseDoneGreenSoft.withValues(
                              alpha: 0.5,
                            ),
                            blurRadius: 14,
                          ),
                        if (isSelected && !isHere)
                          BoxShadow(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.28),
                            blurRadius: 8,
                          ),
                      ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Icon(
                    icon,
                    size: size * 0.46,
                    color: Colors.white.withValues(alpha: wash ? 0.7 : 1),
                  ),
                  if (showCheck)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: kCourseGooseCurrentGoldDeep,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepLabelBadge extends StatelessWidget {
  const _StepLabelBadge({
    required this.label,
    required this.labelKey,
    required this.fill,
    required this.faded,
    required this.onTap,
  });

  final String label;
  final String labelKey;
  final List<Color> fill;
  final bool faded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      key: ValueKey<String>(labelKey),
      onTap: onTap,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: fill,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: faded ? 0.65 : 1),
              width: 1.8,
            ),
            boxShadow: faded
                ? const []
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.1,
                color: Colors.white.withValues(alpha: faded ? 0.78 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueChip extends StatelessWidget {
  const _ContinueChip({
    required this.continueLabel,
    required this.articleTitle,
    required this.tuckedFromLeft,
    required this.onPressed,
  });

  final String continueLabel;
  final String articleTitle;
  final bool tuckedFromLeft;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = articleTitle.trim();
    const tuckPad = kCourseGooseContinueTuck + 6;
    return Material(
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey<String>('course-continue'),
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tuckedFromLeft ? tuckPad : 12,
            10,
            tuckedFromLeft ? 12 : tuckPad,
            10,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title.isNotEmpty) ...[
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Text(
                    continueLabel,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: kCourseGooseDoneGreenDeep,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: kCourseGooseDoneGreenDeep,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<Color> _courseGooseStepFill({
  required bool isHere,
  required bool isComplete,
  required bool locked,
  required bool faded,
}) {
  final List<Color> gradient;
  if (isHere) {
    gradient = const [
      Color(0xFFC5D9B8),
      kCourseGooseDoneGreenSoft,
      kCourseGooseDoneGreenDeep,
    ];
  } else if (isComplete && !locked) {
    gradient = const [
      Color(0xFFF5D76E),
      kCourseGooseCurrentGold,
      kCourseGooseCurrentGoldDeep,
    ];
  } else {
    gradient = const [
      Color(0xFFD1D5DB),
      Color(0xFF9CA3AF),
      Color(0xFF6B7280),
    ];
  }
  final wash = faded && !isHere;
  if (!wash) return gradient;
  return [
    Color.lerp(gradient[0], Colors.white, 0.55)!,
    Color.lerp(gradient[1], Colors.white, 0.55)!,
    Color.lerp(gradient[2], Colors.white, 0.45)!,
  ];
}
