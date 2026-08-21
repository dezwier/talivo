import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_inline_drag_pop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';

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
    this.onReadingStopped,
    this.onFavoriteChanged,
    this.onReadChanged,
    this.onReadMutationApplied,
    this.nextFeature,
    this.onGoToNextArticle,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;

  /// Nested grammar stack that pushed this route — [NavigatorState.pop] matches the swipe.
  final NavigatorState? grammarNavigator;
  final VoidCallback? onReadingStopped;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;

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

    final theme = Theme.of(context);

    final body = Material(
      color: theme.colorScheme.surface,
      child: GrammarArticleDrawerView(
        article: article,
        feature: feature,
        taggedLemmas: taggedLemmas,
        isLoadingTaggedLemmas: isLoadingTaggedLemmas,
        learningLanguageCode: learningLanguageCode,
        nativeLanguageCode: nativeLanguageCode,
        isInlineNavigator: true,
        nextFeature: nextFeature,
        onGoToNextArticle: onGoToNextArticle,
        onFavoriteChanged: onFavoriteChanged,
        onReadChanged: onReadChanged,
        onReadMutationApplied: onReadMutationApplied,
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LockScaffoldDrawerDrag(
        child: GrammarArticleInlineDragPop(
          onPop: popArticle,
          child: article.id <= 0 || !article.hasBody
              ? body
              : GrammarArticleReadHost(
                  grammarArticleId: article.id,
                  onReadingStopped: onReadingStopped,
                  child: body,
                ),
        ),
      ),
    );
  }
}
