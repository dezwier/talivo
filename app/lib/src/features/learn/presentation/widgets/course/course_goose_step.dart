import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_category_labels.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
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
    final fill = _courseGooseStepFill(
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
                fill: fill,
                locked: widget.locked,
                faded: widget.faded,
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
                    fill: fill,
                    faded: widget.faded && !widget.isHere,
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
  final ValueChanged<BuildContext>? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final icon = grammarCatalogCategoryIcon(step.categoryKey);
    final wash = faded && !isHere;
    final showCheck = step.isComplete && !locked && !isHere;
    final brightness = Theme.of(context).brightness;

    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey<String>(CourseGooseStep.stepKey(step.categoryKey)),
            onTap: locked ? () => onLockedTap?.call(context) : onOpen,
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
                  color:
                      wash ? _courseGooseWashedEdge(brightness) : Colors.white,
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
                    color: wash
                        ? _courseGooseWashedInk(brightness, 0.7)
                        : Colors.white,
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
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return GestureDetector(
      key: ValueKey<String>(labelKey),
      onTap: () => onTap(context),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: fill,
          ),
          border: Border.all(
            color: faded ? _courseGooseWashedEdge(brightness) : Colors.white,
            width: 1,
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
            softWrap: false,
            overflow: TextOverflow.visible,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: faded
                  ? _courseGooseWashedInk(brightness, 0.78)
                  : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueChip extends StatelessWidget {
  const _ContinueChip({
    required this.nextLabel,
    required this.articleTitle,
    required this.articleSubtitle,
    required this.tuckedFromLeft,
    required this.onPressed,
  });

  final String nextLabel;
  final String articleTitle;
  final String articleSubtitle;
  final bool tuckedFromLeft;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = articleTitle.trim();
    final subtitle = articleSubtitle.trim();
    const tuckPad = kCourseGooseContinueTuck + 6;
    const tint = LearnHubActionButton.learnTint;
    final accent = LearnHubTileChrome.accent(
      const Color.fromARGB(255, 195, 215, 186),
    );
    return LearnHubTileChrome.wrap(
      fill: LearnHubTileChrome.wash(
        tint,
        theme.colorScheme.surface,
        enabled: true,
      ),
      border: LearnHubTileChrome.edge(tint, theme.colorScheme, enabled: true),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('course-continue'),
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              tuckedFromLeft ? tuckPad : 12,
              10,
              tuckedFromLeft ? 10 : tuckPad,
              10,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        nextLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          height: 1.1,
                          color: accent,
                        ),
                      ),
                      if (title.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tone a locked step sinks towards in dark mode.
const Color _kCourseGooseSink = Color(0xFF23262A);

List<Color> _courseGooseStepFill({
  required bool isHere,
  required bool isComplete,
  required bool locked,
  required bool faded,
  required Brightness brightness,
}) {
  final List<Color> gradient;
  if (isHere) {
    gradient = kCourseGooseGreenGradient;
  } else if (isComplete && !locked) {
    gradient = kCourseGooseGoldGradient;
  } else {
    gradient = const [
      Color(0xFFD1D5DB),
      Color(0xFF9CA3AF),
      Color(0xFF6B7280),
    ];
  }
  final wash = faded && !isHere;
  if (!wash) return gradient;
  // A locked step recedes by washing towards the card behind it. That is white
  // in light mode, but washing towards white on the dark board makes the
  // locked disc the brightest thing on it and leaves the white glyph on top
  // unreadable, so dark mode sinks the disc instead.
  if (brightness == Brightness.dark) {
    return [
      Color.lerp(gradient[0], _kCourseGooseSink, 0.72)!,
      Color.lerp(gradient[1], _kCourseGooseSink, 0.76)!,
      Color.lerp(gradient[2], _kCourseGooseSink, 0.72)!,
    ];
  }
  return [
    Color.lerp(gradient[0], Colors.white, 0.55)!,
    Color.lerp(gradient[1], Colors.white, 0.55)!,
    Color.lerp(gradient[2], Colors.white, 0.45)!,
  ];
}

/// Rim around a washed step. The sunken dark disc needs a stronger one than
/// the pale light-mode disc, since it has little tonal separation of its own.
Color _courseGooseWashedEdge(Brightness brightness) {
  return Colors.white.withValues(
    alpha: brightness == Brightness.dark ? 0.38 : 0.65,
  );
}

/// Icon and label ink on a washed step. Light mode dims it against the pale
/// disc; dark mode keeps it bright, because dimming white on the sunken disc
/// is precisely the unreadable case.
Color _courseGooseWashedInk(Brightness brightness, double lightAlpha) {
  return Colors.white.withValues(
    alpha: brightness == Brightness.dark ? 0.85 : lightAlpha,
  );
}
