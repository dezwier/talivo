import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';

/// Pushed inside the grammar [Navigator] (slide from right); back returns to the catalog list.
class GrammarArticleRoutePage extends StatelessWidget {
  const GrammarArticleRoutePage({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.grammarNavigator,
    this.onFavoriteChanged,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;

  /// Nested grammar stack that pushed this route — [NavigatorState.pop] matches the swipe.
  final NavigatorState? grammarNavigator;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  Widget build(BuildContext context) {
    void popArticle() {
      final nav = grammarNavigator;
      if (nav != null) {
        nav.pop();
        return;
      }
      Navigator.of(context, rootNavigator: false).pop();
    }

    return GrammarArticleScreen(
      article: article,
      feature: feature,
      taggedLemmas: taggedLemmas,
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
      paged: false,
      onDismiss: popArticle,
      onFavoriteChanged: onFavoriteChanged,
    );
  }
}
