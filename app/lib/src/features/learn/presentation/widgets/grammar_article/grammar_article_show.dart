import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';

Future<void> showGrammarArticleDrawer({
  required BuildContext context,
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  GrammarCatalogFeature? feature,
  VoidCallback? onReadingStopped,
  ValueChanged<bool>? onReadChanged,
  VoidCallback? onReadMutationApplied,
}) async {
  final article = await GrammarCatalogService.getArticle(
    grammarCatalogId: grammarCatalogId,
    nativeLanguageCode: nativeLanguageCode,
  );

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
      // Keep drawer usable even if metadata lookup fails.
    }
  }

  GrammarTaggedLemmasResponse? taggedResponse;
  try {
    taggedResponse = await GrammarCatalogService.getTaggedLemmas(
      grammarCatalogId: grammarCatalogId,
    );
  } catch (_) {
    taggedResponse = null;
  }

  if (!context.mounted) return;
  await showGrammarArticleBottomSheet(
    context: context,
    article: article,
    feature: resolvedFeature,
    taggedLemmas: taggedResponse?.lemmas ?? const [],
    isLoadingTaggedLemmas: false,
    learningLanguageCode: learningLanguageCode,
    nativeLanguageCode: nativeLanguageCode,
    onReadingStopped: onReadingStopped,
    onReadChanged: onReadChanged,
    onReadMutationApplied: onReadMutationApplied,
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
      if (article.id <= 0) {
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
