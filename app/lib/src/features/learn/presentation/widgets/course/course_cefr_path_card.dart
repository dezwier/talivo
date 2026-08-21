import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class CourseCefrPathCard extends StatelessWidget {
  const CourseCefrPathCard({
    super.key,
    required this.levels,
    required this.selectedCefr,
    required this.currentCefr,
    this.selectedFeatureId,
    required this.onSelectedCefr,
    required this.onOpenFeature,
    required this.onShowArticles,
    required this.onLockedTap,
  });

  final List<CourseCefrLevel> levels;
  final String? selectedCefr;
  final String? currentCefr;
  final int? selectedFeatureId;
  final ValueChanged<String> onSelectedCefr;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;
  final ValueChanged<CourseCategoryStep> onShowArticles;
  final void Function(String cefr) onLockedTap;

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
            child: Opacity(
              opacity: 0.24,
              child: Image.asset(
                CourseGooseBoard.backgroundAsset,
                fit: BoxFit.cover,
                alignment: const Alignment(0.0, -0.2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final level in levels)
                      Expanded(
                        child: _CefrTabChip(
                          cefr: level.cefr,
                          selected: level.cefr == selected.cefr,
                          unlocked: courseCefrLevelUnlocked(level.cefr, levels),
                          complete: level.isComplete,
                          onTap: () => onSelectedCefr(level.cefr),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: CourseGooseBoard(
                    steps: categorySteps,
                    locked: !isUnlocked,
                    isCurrentLevel: isCurrentLevel,
                    cefr: selected.cefr,
                    currentCategoryKey: isCurrentLevel && isUnlocked
                        ? courseCurrentCategoryKey(categorySteps)
                        : null,
                    selectedFeatureId: selectedFeatureId,
                    onOpen: onOpenFeature,
                    onShowArticles: onShowArticles,
                    onLockedTap: () => onLockedTap(selected!.cefr),
                  ),
                ),
              ],
            ),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pastel = grammarCatalogCefrPastelBg(cefr, colorScheme);
    final onPastel = grammarCatalogOnPastelBg(pastel, colorScheme);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: selected ? pastel : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey<String>('course-tab-$cefr'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  cefr,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? onPastel
                        : colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                if (!unlocked) ...[
                  const SizedBox(width: 3),
                  Icon(
                    Icons.lock_rounded,
                    size: 12,
                    color: colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ] else if (complete) ...[
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: kCourseGooseDoneGreenDeep,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
