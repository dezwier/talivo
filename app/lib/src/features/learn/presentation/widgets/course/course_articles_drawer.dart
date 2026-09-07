import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';

const kCourseArticlesDrawerInitialSize = 0.4;
const kCourseArticlesDrawerMaxSize = 0.9;

Future<void> showCourseArticlesDrawer({
  required BuildContext context,
  required String title,
  required List<GrammarCatalogFeature> features,
  int? selectedFeatureId,
  required ValueChanged<GrammarCatalogFeature> onSelect,
  bool lockUpcoming = true,
  bool showReadCheck = true,
  String? emptyMessage,
  double initialChildSize = kCourseArticlesDrawerInitialSize,
  List<double>? snapSizes = const [kCourseArticlesDrawerInitialSize],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) {
      return DraggableSheetWrapper(
        initialChildSize: initialChildSize,
        minChildSize: 0.25,
        maxChildSize: kCourseArticlesDrawerMaxSize,
        snapSizes: snapSizes,
        childBuilder: (scrollController) => CourseArticlesDrawer(
          title: title,
          features: features,
          selectedFeatureId: selectedFeatureId,
          scrollController: scrollController,
          lockUpcoming: lockUpcoming,
          showReadCheck: showReadCheck,
          emptyMessage: emptyMessage,
          onSelect: (feature) {
            Navigator.of(sheetContext).pop();
            onSelect(feature);
          },
        ),
      );
    },
  );
}

class CourseArticlesDrawer extends StatelessWidget {
  const CourseArticlesDrawer({
    super.key,
    required this.title,
    required this.features,
    this.selectedFeatureId,
    required this.scrollController,
    required this.onSelect,
    this.lockUpcoming = true,
    this.showReadCheck = true,
    this.emptyMessage,
  });

  final String title;
  final List<GrammarCatalogFeature> features;
  final int? selectedFeatureId;
  final ScrollController scrollController;
  final ValueChanged<GrammarCatalogFeature> onSelect;
  final bool lockUpcoming;
  final bool showReadCheck;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final drawerColor = theme.brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          key: const ValueKey<String>('course-articles-drawer'),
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
                  title,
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
                child: CourseArticleList(
                  features: features,
                  selectedFeatureId: selectedFeatureId,
                  showReadCheck: showReadCheck,
                  lockUpcoming: lockUpcoming,
                  emptyMessage: emptyMessage,
                  scrollController: scrollController,
                  backgroundColor: drawerColor,
                  onSelect: onSelect,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
