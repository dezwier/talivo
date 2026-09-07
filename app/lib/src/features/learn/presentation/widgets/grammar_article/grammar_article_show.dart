import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_route_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';

class GrammarArticleDisplay {
  const GrammarArticleDisplay({
    required this.article,
    this.feature,
    this.taggedLemmas = const [],
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
}

Future<GrammarArticleDisplay> loadGrammarArticleDisplay({
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  GrammarCatalogFeature? feature,
}) async {
  GrammarArticle? loadedArticle;
  try {
    loadedArticle = await GrammarCatalogService.getArticle(
      grammarCatalogId: grammarCatalogId,
      nativeLanguageCode: nativeLanguageCode,
    );
  } on NotFoundException {
    loadedArticle = null;
  }

  GrammarCatalogFeature? resolvedFeature = feature;
  final normalizedLearning = learningLanguageCode?.trim().toLowerCase();
  final normalizedNative = nativeLanguageCode.trim().toLowerCase();
  if (resolvedFeature == null &&
      normalizedLearning != null &&
      normalizedLearning.isNotEmpty) {
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: normalizedLearning,
        nativeLanguageCode: normalizedNative,
      );
      for (final f in features) {
        if (f.id == grammarCatalogId) {
          resolvedFeature = f;
          break;
        }
      }
    } catch (_) {
      // Keep the article usable even if metadata lookup fails.
    }
  }

  final article = loadedArticle?.withFeatureFallback(resolvedFeature) ??
      (resolvedFeature != null
          ? GrammarArticle.fromFeature(resolvedFeature)
          : null);
  if (article == null) {
    throw NotFoundException('Grammar article not found');
  }

  GrammarTaggedLemmasResponse? taggedResponse;
  try {
    taggedResponse = await GrammarCatalogService.getTaggedLemmas(
      grammarCatalogId: grammarCatalogId,
    );
  } catch (_) {
    taggedResponse = null;
  }

  return GrammarArticleDisplay(
    article: article,
    feature: resolvedFeature,
    taggedLemmas: taggedResponse?.lemmas ?? const [],
  );
}

/// Favorites and the guide catalog: uncut article as a full screen, same chrome
/// as a course step overlay but without the chapter pager.
Future<void> openGrammarArticleScreen({
  required BuildContext context,
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  GrammarCatalogFeature? feature,
  ValueChanged<bool>? onFavoriteChanged,
}) async {
  final display = await loadGrammarArticleDisplay(
    grammarCatalogId: grammarCatalogId,
    nativeLanguageCode: nativeLanguageCode,
    learningLanguageCode: learningLanguageCode,
    feature: feature,
  );

  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (ctx, _, __) => GrammarArticleRoutePage(
        article: display.article,
        feature: display.feature,
        taggedLemmas: display.taggedLemmas,
        isLoadingTaggedLemmas: false,
        learningLanguageCode: learningLanguageCode,
        nativeLanguageCode: nativeLanguageCode,
        grammarNavigator: Navigator.of(ctx),
        onFavoriteChanged: onFavoriteChanged,
      ),
    ),
  );
}

/// Dictionary grammar tags: uncut article in a bottom sheet with favorite in
/// the top bar. Path/course CEFR articles stay on [GrammarArticleScreen]
/// (paged). Catalog and favorites use [openGrammarArticleScreen].
Future<void> showGrammarArticleDrawer({
  required BuildContext context,
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  GrammarCatalogFeature? feature,
  ValueChanged<bool>? onFavoriteChanged,
}) async {
  final display = await loadGrammarArticleDisplay(
    grammarCatalogId: grammarCatalogId,
    nativeLanguageCode: nativeLanguageCode,
    learningLanguageCode: learningLanguageCode,
    feature: feature,
  );

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (ctx) {
      return DraggableSheetWrapper(
        childBuilder: (scrollController) => GrammarArticleSheet(
          article: display.article,
          feature: display.feature,
          taggedLemmas: display.taggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
          scrollController: scrollController,
          onDismiss: () => Navigator.of(ctx).pop(),
          onFavoriteChanged: onFavoriteChanged,
        ),
      );
    },
  );
}

/// Rounded bottom-sheet chrome: drag handle, favorite/dismiss bar, full article.
class GrammarArticleSheet extends StatelessWidget {
  const GrammarArticleSheet({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.scrollController,
    required this.onDismiss,
    this.onFavoriteChanged,
    this.practiceSessionLoader,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController scrollController;
  final VoidCallback onDismiss;
  final ValueChanged<bool>? onFavoriteChanged;
  final GrammarPracticeSessionLoader? practiceSessionLoader;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: constraints.maxHeight,
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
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
              GrammarArticleTopBar(
                article: article,
                feature: feature,
                onDismiss: onDismiss,
                onFavoriteChanged: onFavoriteChanged,
                showMetaChips: true,
              ),
              Expanded(
                child: GrammarArticleDrawerView(
                  article: article,
                  feature: feature,
                  taggedLemmas: taggedLemmas,
                  isLoadingTaggedLemmas: false,
                  learningLanguageCode: learningLanguageCode,
                  nativeLanguageCode: nativeLanguageCode,
                  scrollController: scrollController,
                  isInlineNavigator: true,
                  showHeadingTitle: true,
                  showMetaChips: false,
                ),
              ),
              GrammarArticlePracticeFooter(
                article: article,
                feature: feature,
                taggedLemmas: taggedLemmas,
                learningLanguageCode: learningLanguageCode,
                nativeLanguageCode: nativeLanguageCode,
                onFavoriteChanged: onFavoriteChanged,
                sessionLoader: practiceSessionLoader,
              ),
            ],
          ),
        );
      },
    );
  }
}
