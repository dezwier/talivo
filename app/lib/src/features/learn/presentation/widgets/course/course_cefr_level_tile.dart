import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseCefrAccordion extends StatelessWidget {
  const CourseCefrAccordion({
    super.key,
    required this.levels,
    required this.expandedCefr,
    required this.currentCefr,
    this.selectedFeatureId,
    required this.onExpandedChanged,
    required this.onOpenFeature,
    required this.onLockedTap,
  });

  final List<CourseCefrLevel> levels;
  final String? expandedCefr;
  final String? currentCefr;
  final int? selectedFeatureId;
  final void Function(String cefr, bool expanded) onExpandedChanged;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;
  final void Function(String cefr) onLockedTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < levels.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: colorScheme.outline.withValues(alpha: 0.12),
              ),
            _CourseLevelSection(
              level: levels[i],
              isExpanded: expandedCefr == levels[i].cefr,
              isUnlocked: courseCefrLevelUnlocked(levels[i].cefr, levels),
              isCurrentLevel: currentCefr == levels[i].cefr,
              selectedFeatureId: selectedFeatureId,
              onExpandedChanged: (expanded) =>
                  onExpandedChanged(levels[i].cefr, expanded),
              onOpenFeature: onOpenFeature,
              onLockedTap: onLockedTap,
            ),
          ],
        ],
      ),
    );
  }
}

class _CourseLevelSection extends StatelessWidget {
  const _CourseLevelSection({
    required this.level,
    required this.isExpanded,
    required this.isUnlocked,
    required this.isCurrentLevel,
    this.selectedFeatureId,
    required this.onExpandedChanged,
    required this.onOpenFeature,
    required this.onLockedTap,
  });

  final CourseCefrLevel level;
  final bool isExpanded;
  final bool isUnlocked;
  final bool isCurrentLevel;
  final int? selectedFeatureId;
  final ValueChanged<bool> onExpandedChanged;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;
  final void Function(String cefr) onLockedTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final headerBg = grammarCatalogCefrPastelBg(level.cefr, colorScheme);
    final headerOnBg = grammarCatalogOnPastelBg(headerBg, colorScheme);
    final currentId = isCurrentLevel ? level.nextUnread?.id : null;

    return _CourseLevelExpansion(
      theme: theme,
      cefr: level.cefr,
      isExpanded: isExpanded,
      onExpandedChanged: onExpandedChanged,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(headerBg, Colors.white, 0.34)!,
                  headerBg,
                  Color.lerp(headerBg, Colors.black, 0.12)!,
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.45),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 2.5,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
            child: Text(
              level.cefr,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: headerOnBg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.courseLevelProgress(level.readCount, level.totalCount),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          Icon(
            level.isComplete
                ? Icons.check_circle_rounded
                : isUnlocked
                    ? Icons.lock_open_rounded
                    : Icons.lock_rounded,
            size: 18,
            color: level.isComplete
                ? kCourseGooseReadSage
                : colorScheme.onSurface.withValues(
                    alpha: isUnlocked ? 0.45 : 0.55,
                  ),
          ),
        ],
      ),
      children: [
        CourseGooseBoard(
          features: level.items,
          locked: !isUnlocked,
          isCurrentLevel: isCurrentLevel,
          currentFeatureId: currentId,
          selectedFeatureId: selectedFeatureId,
          nextCefr: courseNextCefr(level.cefr),
          onOpen: onOpenFeature,
          onLockedTap: () => onLockedTap(level.cefr),
          onNextLevelLockedTap: () =>
              onLockedTap(courseNextCefr(level.cefr) ?? level.cefr),
        ),
      ],
    );
  }
}

class _CourseLevelExpansion extends StatefulWidget {
  const _CourseLevelExpansion({
    required this.theme,
    required this.cefr,
    required this.isExpanded,
    required this.onExpandedChanged,
    required this.title,
    required this.children,
  });

  final ThemeData theme;
  final String cefr;
  final bool isExpanded;
  final ValueChanged<bool> onExpandedChanged;
  final Widget title;
  final List<Widget> children;

  @override
  State<_CourseLevelExpansion> createState() => _CourseLevelExpansionState();
}

class _CourseLevelExpansionState extends State<_CourseLevelExpansion> {
  final ExpansibleController _controller = ExpansibleController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _CourseLevelExpansion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isExpanded == widget.isExpanded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final expanded = _controller.isExpanded;
      if (widget.isExpanded && !expanded) {
        _controller.expand();
      } else if (!widget.isExpanded && expanded) {
        _controller.collapse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = widget.theme.colorScheme.onSurface;
    return Theme(
      data: widget.theme.copyWith(
        dividerColor: Colors.transparent,
        unselectedWidgetColor: onSurface.withValues(alpha: 0.6),
      ),
      child: ExpansionTile(
        controller: _controller,
        initiallyExpanded: widget.isExpanded,
        maintainState: true,
        dense: true,
        minTileHeight: 0,
        tilePadding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
        childrenPadding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: const Border(),
        collapsedShape: const Border(),
        expansionAnimationStyle: const AnimationStyle(
          duration: Duration(milliseconds: 340),
          curve: Curves.easeInOutCubic,
        ),
        onExpansionChanged: widget.onExpandedChanged,
        title: widget.title,
        trailing: AnimatedRotation(
          duration: const Duration(milliseconds: 220),
          turns: widget.isExpanded ? 0.25 : 0,
          child: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: onSurface.withValues(alpha: 0.6),
          ),
        ),
        children: widget.children,
      ),
    );
  }
}
