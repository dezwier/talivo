import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class CourseArticlesScreen extends StatelessWidget {
  const CourseArticlesScreen({
    super.key,
    required this.title,
    required this.categoryKey,
    required this.features,
    this.selectedFeatureId,
    required this.onSelect,
    required this.onDismiss,
  });

  final String title;
  final String categoryKey;
  final List<GrammarCatalogFeature> features;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Material(
      key: const ValueKey<String>('course-articles-screen'),
      color: colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  grammarCatalogCategoryIcon(categoryKey),
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                CircularHeaderActionButton(
                  icon: Icons.close_rounded,
                  onPressed: onDismiss,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
              ],
            ),
          ),
          Expanded(
            child: CourseArticleList(
              features: features,
              selectedFeatureId: selectedFeatureId,
              showReadCheck: true,
              shrinkWrap: false,
              onSelect: onSelect,
            ),
          ),
        ],
      ),
    );
  }
}
