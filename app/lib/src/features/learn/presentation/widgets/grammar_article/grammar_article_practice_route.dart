import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_paged_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_session_tracker.dart';

void openGrammarArticlePracticeLesson({
  required BuildContext context,
  required GrammarArticle article,
  required GrammarCatalogFeature? feature,
  required List<GrammarTaggedLemma> taggedLemmas,
  required String? learningLanguageCode,
  required String? nativeLanguageCode,
  required List<GrammarArticleQuizQuestion> questions,
  ValueChanged<bool>? onFavoriteChanged,
}) {
  Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (ctx, _, __) => Material(
        color: Theme.of(ctx).colorScheme.surface,
        child: SafeArea(
          child: LockScaffoldDrawerDrag(
            child: GrammarArticleSessionTracker(
              articleId: article.id,
              questions: questions,
              creditReadSeconds: false,
              child: KeyedSubtree(
                key: const ValueKey<String>('grammar-article-screen'),
                child: GrammarArticlePagedView(
                  article: GrammarArticle(
                    id: article.id,
                    title: article.title,
                    description: article.description,
                    text: article.text,
                    totalReadSeconds: article.totalReadSeconds,
                    articleRead: article.articleRead,
                    quiz: GrammarArticleQuiz(questions: questions),
                  ),
                  feature: feature,
                  taggedLemmas: taggedLemmas,
                  learningLanguageCode: learningLanguageCode,
                  nativeLanguageCode: nativeLanguageCode,
                  onDismiss: () => Navigator.of(ctx).pop(),
                  quizOnly: true,
                  quizSampleCount: questions.length,
                  markReadOnFinish: false,
                  onFavoriteChanged: onFavoriteChanged,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
