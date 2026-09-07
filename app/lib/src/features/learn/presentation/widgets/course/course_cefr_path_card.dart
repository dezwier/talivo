import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// Top padding 12 + chip ~36 + bottom padding 18.
const _kCourseCefrTabBandHeight = 66.0;

class CourseCefrPathCard extends StatefulWidget {
  const CourseCefrPathCard({
    super.key,
    required this.levels,
    required this.selectedCefr,
    required this.currentCefr,
    this.selectedFeatureId,
    required this.onSelectedCefr,
    required this.onOpenFeature,
    this.onOpenPractice,
    required this.onLockedTap,
    this.tapNotice,
    this.completedPracticeKeys = const {},
  });

  final List<CourseCefrLevel> levels;
  final String? selectedCefr;
  final String? currentCefr;
  final int? selectedFeatureId;
  final ValueChanged<String> onSelectedCefr;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;
  final ValueChanged<CourseCategoryStep>? onOpenPractice;
  final void Function(String cefr, BuildContext tapContext) onLockedTap;
  final String? tapNotice;
  final Set<String> completedPracticeKeys;

  @override
  State<CourseCefrPathCard> createState() => _CourseCefrPathCardState();
}

class _CourseCefrPathCardState extends State<CourseCefrPathCard> {
  late final PageController _pageController;
  final Map<String, GlobalKey> _tabKeys = {};
  bool _lockedHintThisGesture = false;

  @override
  void initState() {
    super.initState();
    _pageController =
        PageController(initialPage: _indexOf(widget.selectedCefr));
  }

  @override
  void didUpdateWidget(covariant CourseCefrPathCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_pageController.hasClients) return;
    if (oldWidget.selectedCefr == widget.selectedCefr) return;
    final next = _indexOf(widget.selectedCefr);
    if ((_pageController.page?.round() ?? next) == next) return;
    _pageController.jumpToPage(next);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  int _indexOf(String? cefr) {
    final index = widget.levels.indexWhere((level) => level.cefr == cefr);
    return index < 0 ? 0 : index;
  }

  int _lastUnlockedIndex() {
    var last = 0;
    for (var i = 0; i < widget.levels.length; i++) {
      if (courseCefrLevelUnlocked(widget.levels[i].cefr, widget.levels)) {
        last = i;
      }
    }
    return last;
  }

  int get _pageCount {
    if (widget.levels.isEmpty) return 0;
    final lastUnlocked = _lastUnlockedIndex();
    final selected = _indexOf(widget.selectedCefr);
    return (lastUnlocked > selected ? lastUnlocked : selected) + 1;
  }

  CourseCefrLevel? get _nextLockedLevel {
    for (final level in widget.levels) {
      if (!courseCefrLevelUnlocked(level.cefr, widget.levels)) return level;
    }
    return null;
  }

  GlobalKey _tabKey(String cefr) => _tabKeys.putIfAbsent(cefr, GlobalKey.new);

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    if (notification is ScrollStartNotification) {
      _lockedHintThisGesture = false;
      return false;
    }
    if (notification is OverscrollNotification &&
        notification.overscroll > 0 &&
        !_lockedHintThisGesture) {
      final next = _nextLockedLevel;
      if (next != null) {
        _lockedHintThisGesture = true;
        final tapContext = _tabKey(next.cefr).currentContext ?? context;
        widget.onLockedTap(next.cefr, tapContext);
      }
    }
    return false;
  }

  void _onPageChanged(int index) {
    if (index < 0 || index >= widget.levels.length) return;
    final level = widget.levels[index];
    if (!courseCefrLevelUnlocked(level.cefr, widget.levels)) return;
    if (level.cefr != widget.selectedCefr) {
      widget.onSelectedCefr(level.cefr);
    }
  }

  void _onTabTap(CourseCefrLevel level, BuildContext tapContext) {
    if (!courseCefrLevelUnlocked(level.cefr, widget.levels)) {
      widget.onLockedTap(level.cefr, tapContext);
      return;
    }
    final index = _indexOf(level.cefr);
    if (_pageController.hasClients &&
        (_pageController.page?.round() ?? index) != index) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else if (level.cefr != widget.selectedCefr) {
      widget.onSelectedCefr(level.cefr);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final levels = widget.levels;
    if (levels.isEmpty) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
        boxShadow: LearnHubTileChrome.shadow,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return AnimatedBuilder(
              animation: _pageController,
              builder: (context, child) {
                final page = _pageController.hasClients
                    ? (_pageController.page ??
                        _indexOf(widget.selectedCefr).toDouble())
                    : _indexOf(widget.selectedCefr).toDouble();
                final left = page.floor().clamp(0, levels.length - 1);
                final right = page.ceil().clamp(0, levels.length - 1);
                final t = (page - left).clamp(0.0, 1.0);
                final height = _kCourseCefrTabBandHeight +
                    Tween<double>(
                      begin: courseGooseBoardHeightFor(
                        level: levels[left],
                        width: width,
                      ),
                      end: courseGooseBoardHeightFor(
                        level: levels[right],
                        width: width,
                      ),
                    ).transform(t);
                return SizedBox(
                  height: height,
                  child: child,
                );
              },
              child: Stack(
                children: [
                  NotificationListener<ScrollNotification>(
                    onNotification: _onScrollNotification,
                    child: PageView.builder(
                      key: const ValueKey<String>('course-path-pages'),
                      controller: _pageController,
                      physics: const PageScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                      itemCount: _pageCount,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) {
                        final level = levels[index];
                        final isUnlocked =
                            courseCefrLevelUnlocked(level.cefr, levels);
                        final categorySteps = buildCoursePathSteps(
                          level.items,
                          cefr: level.cefr,
                          completedPracticeKeys: widget.completedPracticeKeys,
                        );
                        final isCurrentLevel = widget.currentCefr == level.cefr;
                        return Stack(
                          children: [
                            Positioned.fill(
                              child:
                                  CourseGoosePathBackground(cefr: level.cefr),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(
                                top: _kCourseCefrTabBandHeight,
                              ),
                              child: CourseGooseBoard(
                                steps: categorySteps,
                                locked: !isUnlocked,
                                isCurrentLevel: isCurrentLevel,
                                cefr: level.cefr,
                                currentCategoryKey: isCurrentLevel && isUnlocked
                                    ? courseCurrentCategoryKey(categorySteps)
                                    : null,
                                selectedFeatureId: widget.selectedFeatureId,
                                onOpen: widget.onOpenFeature,
                                onOpenPractice: widget.onOpenPractice,
                                onLockedTap: (tapContext) =>
                                    widget.onLockedTap(level.cefr, tapContext),
                                tapNotice: widget.tapNotice,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: _kCourseCefrTabBandHeight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                      child: Row(
                        children: [
                          for (final level in levels)
                            Expanded(
                              child: AppSnackbarAnchor(
                                key: _tabKey(level.cefr),
                                child: _CefrTabChip(
                                  cefr: level.cefr,
                                  selected: level.cefr == widget.selectedCefr,
                                  unlocked: courseCefrLevelUnlocked(
                                    level.cefr,
                                    levels,
                                  ),
                                  complete: level.isComplete,
                                  onTap: (tapContext) =>
                                      _onTabTap(level, tapContext),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CefrTabChip extends StatelessWidget {
  const _CefrTabChip({
    required this.cefr,
    required this.selected,
    required this.unlocked,
    required this.complete,
    required this.onTap,
  });

  final String cefr;
  final bool selected;
  final bool unlocked;
  final bool complete;
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final fill = courseCefrTabGradient(cefr);
    final accent = courseCefrTabAccent(cefr);
    final labelColor = selected
        ? Colors.white
        : unlocked
            ? accent
            : colorScheme.onSurface.withValues(alpha: 0.45);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey<String>('course-tab-$cefr'),
          onTap: () => onTap(context),
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: fill,
                    )
                  : null,
              border: selected
                  ? Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.4,
                    )
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    cefr,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: labelColor,
                    ),
                  ),
                  if (unlocked && complete) ...[
                    const SizedBox(width: 3),
                    Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: selected ? Colors.white : accent,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CoursePathSubtitle extends StatelessWidget {
  const CoursePathSubtitle({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface.withValues(alpha: 0.55),
            ),
      ),
    );
  }
}
