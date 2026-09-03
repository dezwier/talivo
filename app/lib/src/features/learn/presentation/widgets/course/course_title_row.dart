import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_versions_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Cards-style Course title: icon, name, optional catalog version, Tips.
class CourseTitleRow extends StatelessWidget {
  const CourseTitleRow({
    super.key,
    required this.catalogModels,
    required this.catalogModel,
    required this.onSelectCatalogModel,
    required this.onTipsPressed,
  });

  final List<String> catalogModels;
  final String? catalogModel;
  final ValueChanged<String> onSelectCatalogModel;
  final VoidCallback onTipsPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.route_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.navCourse,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        if (catalogModels.length > 1) ...[
          CourseCatalogVersionsButton(
            models: catalogModels,
            selectedModel: catalogModel,
            onSelectModel: onSelectCatalogModel,
          ),
          const SizedBox(width: 8),
        ],
        TipsBadgeButton(
          onPressed: onTipsPressed,
          tooltip: l10n.courseHowToUseCourse,
        ),
      ],
    );
  }
}
