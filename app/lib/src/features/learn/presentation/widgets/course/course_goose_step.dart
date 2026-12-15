import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_category_labels.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'course_goose_step_chrome.dart';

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
    this.lockedHint,
    this.tapNotice,
    required this.onOpen,
    this.onOpenPractice,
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
  final String? lockedHint;

  /// When set, every tap shows this notice instead of opening articles.
  final String? tapNotice;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final ValueChanged<CourseCategoryStep>? onOpenPractice;
  final ValueChanged<BuildContext>? onLockedTap;

  static String stepKey(String categoryKey) =>
      'course-step-${categoryKey.replaceAll(' ', '-')}';

  static String labelKey(String categoryKey) =>
      'course-step-label-${categoryKey.replaceAll(' ', '-')}';

  @override
  State<CourseGooseStep> createState() => _CourseGooseStepState();
}

class _CourseGooseStepState extends State<CourseGooseStep> {
  bool _showTapNotice(BuildContext tapContext) {
    final notice = widget.tapNotice;
    if (notice == null || notice.isEmpty) return false;
    AppSnackbar.showNeutralAt(tapContext, message: notice);
    return true;
  }

  void _onLockedTap(BuildContext tapContext) {
    if (_showTapNotice(tapContext)) return;
    final hint = widget.lockedHint;
    if (hint != null && hint.isNotEmpty) {
      AppSnackbar.showNeutralAt(tapContext, message: hint);
      return;
    }
    widget.onLockedTap?.call(tapContext);
  }

  void _openStep() {
    if (widget.step.isPractice) {
      widget.onOpenPractice?.call(widget.step);
      return;
    }
    widget.onOpen(widget.step.openFeature);
  }

  void _onContinueTap() {
    if (_showTapNotice(context)) return;
    if (widget.locked) {
      _onLockedTap(context);
      return;
    }
    _openStep();
  }

  void _onNodeTap() {
    _showArticlesDrawer();
  }

  void _onLabelTap() {
    _showArticlesDrawer();
  }

  void _showArticlesDrawer() {
    if (_showTapNotice(context)) return;
    if (widget.locked) {
      _onLockedTap(context);
      return;
    }
    if (widget.step.isPractice) {
      widget.onOpenPractice?.call(widget.step);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    showCourseArticlesDrawer(
      context: context,
      title: courseCategoryAccessibleName(l10n, widget.step.categoryKey),
      features: widget.step.items,
      selectedFeatureId: widget.selectedFeatureId,
      onSelect: widget.onOpen,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = courseCategoryAccessibleName(l10n, widget.step.categoryKey);
    final size =
        widget.isHere ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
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
    final nextTitle =
        widget.step.isPractice ? label : widget.step.openFeature.displayTitle;
    final nextSubtitle = widget.step.isPractice
        ? ''
        : widget.step.openFeature.articleDescription.trim();
    final tone = _StepTone.of(
      isHere: widget.isHere,
      isComplete: widget.step.isComplete,
      locked: widget.locked,
      faded: widget.faded,
      brightness: Theme.of(context).brightness,
    );
    final continueChip = widget.isHere && !widget.locked
        ? _ContinueChip(
            nextLabel: l10n.courseNextLesson,
            articleTitle: nextTitle,
            articleSubtitle: nextSubtitle,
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
                minHeight: 0,
                maxHeight: double.infinity,
                alignment: Alignment.centerLeft,
                child: continueChip,
              ),
            ),
          Positioned(
            left: nodeLeft,
            top: nodeTop,
            child: AppSnackbarAnchor(
              child: _StepNode(
                step: widget.step,
                label: label,
                size: size,
                tone: tone,
                locked: widget.locked,
                isHere: widget.isHere,
                isSelected: widget.isSelected,
                onOpen: _onNodeTap,
                onLockedTap: _onLockedTap,
              ),
            ),
          ),
          Positioned(
            left: widget.center.dx,
            top: nodeTop + size - 10,
            child: FractionalTranslation(
              translation: const Offset(-0.5, 0),
              child: UnconstrainedBox(
                child: AppSnackbarAnchor(
                  child: _StepLabelBadge(
                    label: label,
                    labelKey: CourseGooseStep.labelKey(widget.step.categoryKey),
                    tone: tone,
                    onTap: (tapContext) {
                      if (widget.locked) {
                        _onLockedTap(tapContext);
                      } else {
                        _onLabelTap();
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
