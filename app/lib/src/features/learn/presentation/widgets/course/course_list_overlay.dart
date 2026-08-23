import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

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
      final theme = Theme.of(context);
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
              color: theme.colorScheme.surface,
              shadowColor: Colors.black.withValues(alpha: 0.18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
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
    this.lockUpcoming = false,
    this.scrollController,
    this.backgroundColor,
    this.shrinkWrap = true,
    required this.onSelect,
  });

  final List<GrammarCatalogFeature> features;
  final int? selectedFeatureId;
  final String? emptyMessage;
  final bool showReadCheck;
  /// When true, articles after the first unread one are greyed out and locked.
  final bool lockUpcoming;
  final ScrollController? scrollController;
  final Color? backgroundColor;
  final bool shrinkWrap;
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
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(
        0,
        6,
        0,
        6 + MediaQuery.paddingOf(context).bottom,
      ),
      shrinkWrap: scrollController == null && shrinkWrap,
      children: [
        for (var i = 0; i < features.length; i++)
          _courseArticleRow(
            context,
            feature: features[i],
            locked: _isUpcomingLocked(i),
          ),
      ],
    );
  }

  bool _isUpcomingLocked(int index) {
    if (!lockUpcoming) return false;
    final firstUnread = features.indexWhere((f) => !f.articleRead);
    if (firstUnread < 0) return false;
    return index > firstUnread;
  }

  Widget _courseArticleRow(
    BuildContext context, {
    required GrammarCatalogFeature feature,
    required bool locked,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Builder(
      builder: (rowContext) {
        return GrammarCatalogFeatureRow(
          onTap: () {
            if (locked) {
              AppSnackbar.showNeutralAt(
                rowContext,
                message: l10n.courseLocked,
              );
              return;
            }
            onSelect(feature);
          },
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
          isLocked: locked,
          backgroundColor: backgroundColor,
        );
      },
    );
  }
}
