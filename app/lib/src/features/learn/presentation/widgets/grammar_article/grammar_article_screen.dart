import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_inline_drag_pop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_paged_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';

class GrammarArticleScreen extends StatelessWidget {
  const GrammarArticleScreen({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.onDismiss,
    this.paged = false,
    this.quizOnly = false,
    this.quizSampleCount,
    this.markReadOnFinish = true,
    this.onFavoriteChanged,
    this.onReadChanged,
    this.onReadMutationApplied,
    this.practiceSessionLoader,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final VoidCallback onDismiss;
  final bool paged;
  final bool quizOnly;
  final int? quizSampleCount;
  final bool markReadOnFinish;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;
  final GrammarPracticeSessionLoader? practiceSessionLoader;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final body = paged
        ? GrammarArticlePagedView(
            article: article,
            feature: feature,
            taggedLemmas: taggedLemmas,
            learningLanguageCode: learningLanguageCode,
            nativeLanguageCode: nativeLanguageCode,
            onDismiss: onDismiss,
            quizOnly: quizOnly,
            quizSampleCount: quizSampleCount,
            markReadOnFinish: markReadOnFinish,
            onFavoriteChanged: onFavoriteChanged,
            onReadChanged: onReadChanged,
            onReadMutationApplied: onReadMutationApplied,
          )
        : GrammarArticleDrawerView(
            article: article,
            feature: feature,
            taggedLemmas: taggedLemmas,
            isLoadingTaggedLemmas: false,
            learningLanguageCode: learningLanguageCode,
            nativeLanguageCode: nativeLanguageCode,
            isInlineNavigator: true,
            showHeadingTitle: true,
            showMetaChips: false,
          );

    Widget content;
    if (paged) {
      // No full-screen Material here: a long intro back-drag reveals the path
      // card behind the overlay. The sliding chapter itself is opaque.
      content = body;
    } else {
      content = Material(
        color: colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GrammarArticleTopBar(
              article: article,
              feature: feature,
              onDismiss: onDismiss,
              onFavoriteChanged: onFavoriteChanged,
              showMetaChips: true,
            ),
            Expanded(child: body),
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
      content = GrammarArticleInlineDragPop(
        onPop: onDismiss,
        child: content,
      );
    }

    return LockScaffoldDrawerDrag(
      child: KeyedSubtree(
        key: const ValueKey<String>('grammar-article-screen'),
        child: content,
      ),
    );
  }
}
