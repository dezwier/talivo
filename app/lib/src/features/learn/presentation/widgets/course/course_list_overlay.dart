import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

OverlayEntry insertCourseListOverlay({
  required BuildContext context,
  required double top,
  required Widget child,
  required VoidCallback onDismiss,
}) {
  final width = MediaQuery.sizeOf(context).width;
  const margin = 12.0;
  final entry = OverlayEntry(
    builder: (context) {
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onDismiss,
            ),
          ),
          Positioned(
            left: margin,
            right: margin,
            top: top,
            child: Material(
              elevation: 10,
              color: Theme.of(context).colorScheme.surface,
              shadowColor: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: 320,
                  maxWidth: width - 2 * margin,
                ),
                child: child,
              ),
            ),
          ),
        ],
      );
    },
  );
  Overlay.of(context).insert(entry);
  return entry;
}

class CourseArticleList extends StatelessWidget {
  const CourseArticleList({
    super.key,
    required this.features,
    this.selectedFeatureId,
    this.emptyMessage,
    this.showReadCheck = false,
    required this.onSelect,
  });

  final List<GrammarCatalogFeature> features;
  final int? selectedFeatureId;
  final String? emptyMessage;
  final bool showReadCheck;
  final ValueChanged<GrammarCatalogFeature> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (features.isEmpty) {
      return ListTile(
        dense: true,
        title: Text(
          emptyMessage ?? '',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      shrinkWrap: true,
      children: [
        for (final feature in features)
          GrammarCatalogFeatureRow(
            onTap: () => onSelect(feature),
            isSelected: feature.id == selectedFeatureId,
            categoryLabel: grammarCatalogCategoryFromFeatureName(feature.name),
            cefr: feature.cefr,
            showCategoryIcon: false,
            title: feature.displayTitle,
            description: feature.articleDescription,
            step: feature.step,
            isRead: feature.articleRead,
            dimWhenRead: false,
            showReadCheck: showReadCheck,
          ),
      ],
    );
  }
}
