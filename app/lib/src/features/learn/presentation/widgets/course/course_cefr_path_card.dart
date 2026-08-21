import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';

class CourseCefrPathCard extends StatelessWidget {
  const CourseCefrPathCard({
    super.key,
    required this.levels,
    required this.selectedCefr,
    required this.currentCefr,
    this.selectedFeatureId,
    required this.onSelectedCefr,
    required this.onOpenFeature,
    required this.onLockedTap,
  });

  final List<CourseCefrLevel> levels;
  final String? selectedCefr;
  final String? currentCefr;
  final int? selectedFeatureId;
  final ValueChanged<String> onSelectedCefr;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;
  final void Function(String cefr, BuildContext tapContext) onLockedTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    CourseCefrLevel? selected;
    for (final level in levels) {
      if (level.cefr == selectedCefr) {
        selected = level;
        break;
      }
    }
    selected ??= levels.isEmpty ? null : levels.first;
    if (selected == null) return const SizedBox.shrink();

    final isUnlocked = courseCefrLevelUnlocked(selected.cefr, levels);
    final categorySteps = buildCourseCategorySteps(selected.items);
    final isCurrentLevel = currentCefr == selected.cefr;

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
      child: Stack(
        children: [
          Positioned.fill(
            child: CourseGoosePathBackground(cefr: selected.cefr),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                child: Row(
                  children: [
                    for (final level in levels)
                      Expanded(
                        child: _CefrTabChip(
                          cefr: level.cefr,
                          selected: level.cefr == selected.cefr,
                          unlocked: courseCefrLevelUnlocked(level.cefr, levels),
                          complete: level.isComplete,
                          onTap: (tapContext) {
                            onSelectedCefr(level.cefr);
                            if (!courseCefrLevelUnlocked(level.cefr, levels)) {
                              onLockedTap(level.cefr, tapContext);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
              CourseGooseBoard(
                steps: categorySteps,
                locked: !isUnlocked,
                isCurrentLevel: isCurrentLevel,
                cefr: selected.cefr,
                currentCategoryKey: isCurrentLevel && isUnlocked
                    ? courseCurrentCategoryKey(categorySteps)
                    : null,
                selectedFeatureId: selectedFeatureId,
                onOpen: onOpenFeature,
                onLockedTap: (tapContext) =>
                    onLockedTap(selected!.cefr, tapContext),
              ),
            ],
          ),
        ],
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
                  if (!unlocked) ...[
                    const SizedBox(width: 3),
                    Icon(
                      Icons.lock_rounded,
                      size: 12,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : colorScheme.onSurface.withValues(alpha: 0.45),
                    ),
                  ] else if (complete) ...[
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
