import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const kCoursePracticeFilterSheetInitialSize = 0.55;
const kCoursePracticeFilterSheetMaxSize = 0.9;

Future<void> showCoursePracticeFilterSheet({
  required BuildContext context,
  required List<GrammarCatalogFeature> readArticles,
  required CoursePracticeFilter filter,
  required ValueChanged<CoursePracticeFilter> onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) {
      return DraggableSheetWrapper(
        initialChildSize: kCoursePracticeFilterSheetInitialSize,
        minChildSize: 0.25,
        maxChildSize: kCoursePracticeFilterSheetMaxSize,
        snapSizes: const [kCoursePracticeFilterSheetInitialSize],
        childBuilder: (scrollController) => CoursePracticeFilterSheet(
          readArticles: readArticles,
          initial: filter,
          scrollController: scrollController,
          onChanged: onChanged,
        ),
      );
    },
  );
}

class CoursePracticeFilterSheet extends StatefulWidget {
  const CoursePracticeFilterSheet({
    super.key,
    required this.readArticles,
    required this.initial,
    required this.scrollController,
    required this.onChanged,
  });

  final List<GrammarCatalogFeature> readArticles;
  final CoursePracticeFilter initial;
  final ScrollController scrollController;
  final ValueChanged<CoursePracticeFilter> onChanged;

  @override
  State<CoursePracticeFilterSheet> createState() =>
      _CoursePracticeFilterSheetState();
}

class _CoursePracticeFilterSheetState extends State<CoursePracticeFilterSheet> {
  late CoursePracticeFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initial;
  }

  Set<String> get _readCefrs => coursePracticeReadCefrs(widget.readArticles);

  void _emit(CoursePracticeFilter next) {
    setState(() => _filter = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final drawerColor = theme.brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final visible = coursePracticeFilterVisibleArticles(
      _filter,
      widget.readArticles,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          key: const ValueKey<String>('course-practice-filter-sheet'),
          height: constraints.maxHeight,
          decoration: BoxDecoration(
            color: drawerColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l10n.coursePracticeFilterTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: ListView(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    Text(
                      l10n.coursePracticeFilterCefr,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _CefrChipRow(
                      readCefrs: _readCefrs,
                      selectedCefrs: _filter.selectedCefrs,
                      onToggle: (cefr) => _emit(
                        coursePracticeFilterToggleCefr(
                          filter: _filter,
                          cefr: cefr,
                          readCefrs: _readCefrs,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _FavoritesToggle(
                      value: _filter.favoritesOnly,
                      onChanged: (value) => _emit(
                        coursePracticeFilterToggleFavorite(
                          filter: _filter,
                          favoritesOnly: value,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ArticlesExpansion(
                      articles: visible,
                      excludedIds: _filter.excludedIds,
                      onToggle: (id, included) => _emit(
                        coursePracticeFilterToggleArticle(
                          filter: _filter,
                          articleId: id,
                          included: included,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CefrChipRow extends StatelessWidget {
  const _CefrChipRow({
    required this.readCefrs,
    required this.selectedCefrs,
    required this.onToggle,
  });

  final Set<String> readCefrs;
  final Set<String> selectedCefrs;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final allSelected = selectedCefrs.isEmpty;
    return Row(
      children: [
        for (var i = 0; i < kCourseCefrOrder.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _CefrChip(
              label: kCourseCefrOrder[i],
              enabled: readCefrs.contains(kCourseCefrOrder[i]),
              selected: readCefrs.contains(kCourseCefrOrder[i]) &&
                  (allSelected || selectedCefrs.contains(kCourseCefrOrder[i])),
              onPressed: () => onToggle(kCourseCefrOrder[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _CefrChip extends StatelessWidget {
  const _CefrChip({
    required this.label,
    required this.enabled,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = courseCefrTabAccent(label);
    final bg = !enabled
        ? accent.withValues(alpha: 0.12)
        : selected
            ? accent
            : accent.withValues(alpha: 0.22);
    final fg = !enabled
        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.28)
        : selected
            ? Colors.white
            : accent;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey<String>('course-practice-filter-cefr-$label'),
        onTap: enabled ? onPressed : null,
        child: SizedBox(
          height: 40,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FavoritesToggle extends StatelessWidget {
  const _FavoritesToggle({
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fill =
        value ? scheme.primary.withValues(alpha: 0.12) : scheme.surface;
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const ValueKey<String>('course-practice-filter-favorites'),
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              Icon(
                value ? Icons.star_rounded : Icons.star_outline_rounded,
                color: value
                    ? const Color(0xFFE6A817)
                    : scheme.onSurface.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.coursePracticeFilterFavorites,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.coursePracticeFilterFavoritesHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                child: Switch.adaptive(
                  value: value,
                  onChanged: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArticlesExpansion extends StatelessWidget {
  const _ArticlesExpansion({
    required this.articles,
    required this.excludedIds,
    required this.onToggle,
  });

  final List<GrammarCatalogFeature> articles;
  final Set<int> excludedIds;
  final void Function(int id, bool included) onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final includedCount =
        articles.where((f) => !excludedIds.contains(f.id)).length;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const ValueKey<String>('course-practice-filter-articles'),
        initiallyExpanded: false,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: Text(
          l10n.coursePracticeFilterArticles,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          l10n.coursePracticeArticleCount(includedCount),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
        children: [
          if (articles.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l10n.coursePracticeFilterEmpty,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
            )
          else
            for (final article in articles)
              CheckboxListTile(
                key: ValueKey<String>(
                  'course-practice-filter-article-${article.id}',
                ),
                value: !excludedIds.contains(article.id),
                onChanged: (checked) => onToggle(article.id, checked ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(
                  article.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  courseNormalizeCefr(article.cefr),
                  style: theme.textTheme.bodySmall,
                ),
                secondary: article.articleFavorite
                    ? const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFE6A817),
                        size: 20,
                      )
                    : null,
              ),
        ],
      ),
    );
  }
}
