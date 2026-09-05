import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Soft gold landscape behind the Course favorites / catalog card.
const String kCourseLibraryAsset = 'assets/images/talks/articles.jpg';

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

/// Compact gold card: Favorites (primary) and Full catalog (secondary).
class CourseShortcutCards extends StatelessWidget {
  const CourseShortcutCards({
    super.key,
    required this.favorites,
    this.selectedFeatureId,
    required this.onOpenCatalog,
    required this.onOpenFavorite,
    this.catalogTutorialKey,
    this.favoritesTutorialKey,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final VoidCallback onOpenCatalog;
  final ValueChanged<GrammarCatalogFeature> onOpenFavorite;
  final Key? catalogTutorialKey;
  final Key? favoritesTutorialKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    const tint = LearnHubActionButton.reviewTint;
    final accent = courseHubAccent(tint, enabled: true, scheme: scheme);
    final actionRadius = BorderRadius.circular(LearnHubTileChrome.radius);

    return CourseHubLandscapeCard(
      tint: tint,
      imageAsset: kCourseLibraryAsset,
      imageAlignment: const Alignment(0.25, 0.0),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: RepaintBoundary(
              key: favoritesTutorialKey,
              child: FilledButton.icon(
                key: const ValueKey<String>('course-open-favorites'),
                onPressed: () => openCourseFavoritesDrawer(
                  context: context,
                  favorites: favorites,
                  selectedFeatureId: selectedFeatureId,
                  onOpenFeature: onOpenFavorite,
                ),
                icon: const Icon(Icons.star_rounded, size: 18),
                label: Text(
                  l10n.grammarCatalogFavoritesSectionTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(0, CourseHubCtaButton.compactHeight),
                  maximumSize:
                      const Size(double.infinity, CourseHubCtaButton.compactHeight),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: actionRadius,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: RepaintBoundary(
              key: catalogTutorialKey,
              child: FilledButton.icon(
                key: const ValueKey<String>('course-open-catalog'),
                onPressed: onOpenCatalog,
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                label: Text(
                  l10n.courseFullCatalogTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.surface,
                  foregroundColor: accent,
                  elevation: 0,
                  minimumSize: const Size(0, CourseHubCtaButton.compactHeight),
                  maximumSize:
                      const Size(double.infinity, CourseHubCtaButton.compactHeight),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: actionRadius,
                    side: BorderSide(
                      color: accent.withValues(alpha: 0.28),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
