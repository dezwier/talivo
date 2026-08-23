import 'package:flutter/material.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';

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

/// Catalog / dictionary: full-screen uncut article with favorite in the top bar.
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
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (ctx) {
        return GrammarArticleScreen(
          article: display.article,
          feature: display.feature,
          taggedLemmas: display.taggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
          paged: false,
          onDismiss: () => Navigator.of(ctx).pop(),
          onFavoriteChanged: onFavoriteChanged,
        );
      },
    ),
  );
}
