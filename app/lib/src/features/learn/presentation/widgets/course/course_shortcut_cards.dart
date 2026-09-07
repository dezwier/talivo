import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void openCourseFavoritesDrawer({
  required BuildContext context,
  required List<GrammarCatalogFeature> favorites,
  int? selectedFeatureId,
  required ValueChanged<GrammarCatalogFeature> onOpenFeature,
}) {
  final l10n = AppLocalizations.of(context)!;
  showCourseArticlesDrawer(
    context: context,
    title: l10n.grammarCatalogFavoritesSectionTitle,
    features: favorites,
    selectedFeatureId: selectedFeatureId,
    lockUpcoming: false,
    emptyMessage: l10n.grammarCatalogFavoritesSectionSubtitle,
    initialChildSize: 0.9,
    snapSizes: null,
    onSelect: onOpenFeature,
  );
}

/// Favorites and Full catalog actions, used as secondary buttons on the
/// next-lesson card.
class CourseShortcutCards extends StatelessWidget {
  const CourseShortcutCards({
    super.key,
    required this.favorites,
    this.selectedFeatureId,
    required this.onOpenCatalog,
    required this.onOpenFavorite,
    this.accent,
    this.catalogTutorialKey,
    this.favoritesTutorialKey,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final VoidCallback onOpenCatalog;
  final ValueChanged<GrammarCatalogFeature> onOpenFavorite;
  final Color? accent;
  final Key? catalogTutorialKey;
  final Key? favoritesTutorialKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final color = accent ??
        courseHubAccent(
          LearnHubActionButton.learnTint,
          enabled: true,
          scheme: scheme,
        );

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: RepaintBoundary(
            key: favoritesTutorialKey,
            child: _SecondaryLibraryButton(
              buttonKey: const ValueKey<String>('course-open-favorites'),
              icon: Icons.star_rounded,
              label: l10n.grammarCatalogFavoritesSectionTitle,
              accent: color,
              onPressed: () => openCourseFavoritesDrawer(
                context: context,
                favorites: favorites,
                selectedFeatureId: selectedFeatureId,
                onOpenFeature: onOpenFavorite,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: RepaintBoundary(
            key: catalogTutorialKey,
            child: _SecondaryLibraryButton(
              buttonKey: const ValueKey<String>('course-open-catalog'),
              icon: Icons.menu_book_rounded,
              label: l10n.courseFullCatalogTitle,
              accent: color,
              onPressed: onOpenCatalog,
            ),
          ),
        ),
      ],
    );
  }
}

class _SecondaryLibraryButton extends StatelessWidget {
  const _SecondaryLibraryButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.accent,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actionRadius = BorderRadius.circular(LearnHubTileChrome.radius);
    return FilledButton.icon(
      key: buttonKey,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: FilledButton.styleFrom(
        backgroundColor: scheme.surface.withValues(alpha: 0.92),
        foregroundColor: accent,
        elevation: 0,
        minimumSize: const Size(0, CourseHubCtaButton.compactHeight),
        maximumSize: const Size(
          double.infinity,
          CourseHubCtaButton.compactHeight,
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(
          borderRadius: actionRadius,
          side: BorderSide(color: accent.withValues(alpha: 0.28)),
        ),
      ),
    );
  }
}
