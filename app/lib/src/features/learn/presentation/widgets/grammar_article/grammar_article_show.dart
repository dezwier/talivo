import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';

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
  int? userId,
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
        userId: userId,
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

Future<void> showGrammarArticleDrawer({
  required BuildContext context,
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  int? userId,
  GrammarCatalogFeature? feature,
  VoidCallback? onReadingStopped,
  ValueChanged<bool>? onReadChanged,
  VoidCallback? onReadMutationApplied,
  ValueChanged<bool>? onFavoriteChanged,
}) async {
  final display = await loadGrammarArticleDisplay(
    grammarCatalogId: grammarCatalogId,
    nativeLanguageCode: nativeLanguageCode,
    learningLanguageCode: learningLanguageCode,
    userId: userId,
    feature: feature,
  );

  if (!context.mounted) return;
  await showGrammarArticleBottomSheet(
    context: context,
    article: display.article,
    feature: display.feature,
    taggedLemmas: display.taggedLemmas,
    isLoadingTaggedLemmas: false,
    learningLanguageCode: learningLanguageCode,
    nativeLanguageCode: nativeLanguageCode,
    onReadingStopped: onReadingStopped,
    onReadChanged: onReadChanged,
    onReadMutationApplied: onReadMutationApplied,
    onFavoriteChanged: onFavoriteChanged,
  );
}

Future<void> showGrammarArticleBottomSheet({
  required BuildContext context,
  required GrammarArticle article,
  GrammarCatalogFeature? feature,
  List<GrammarTaggedLemma> taggedLemmas = const [],
  bool isLoadingTaggedLemmas = false,
  String? learningLanguageCode,
  String? nativeLanguageCode,
  VoidCallback? onReadingStopped,
  ValueChanged<bool>? onFavoriteChanged,
  ValueChanged<bool>? onReadChanged,
  VoidCallback? onReadMutationApplied,
  GrammarCatalogFeature? nextFeature,
  VoidCallback? onGoToNextArticle,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (ctx) {
      final sheet = DraggableSheetWrapper(
        childBuilder: (scrollController) => GrammarArticleDrawerView(
          article: article,
          feature: feature,
          taggedLemmas: taggedLemmas,
          isLoadingTaggedLemmas: isLoadingTaggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
          scrollController: scrollController,
          nextFeature: nextFeature,
          onGoToNextArticle: onGoToNextArticle,
          onFavoriteChanged: onFavoriteChanged,
          onReadChanged: onReadChanged,
          onReadMutationApplied: onReadMutationApplied,
        ),
      );
      if (article.id <= 0 || !article.hasBody) {
        return sheet;
      }
      return GrammarArticleReadHost(
        grammarArticleId: article.id,
        onReadingStopped: onReadingStopped,
        child: sheet,
      );
    },
  );
}
