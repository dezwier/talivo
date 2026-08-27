import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_inline_drag_pop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_paged_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_session_tracker.dart';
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
    final Widget body;
    if (paged) {
      body = GrammarArticlePagedView(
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
      );
    } else {
      body = _FullArticlePracticeHost(
        article: article,
        feature: feature,
        taggedLemmas: taggedLemmas,
        learningLanguageCode: learningLanguageCode,
        nativeLanguageCode: nativeLanguageCode,
        onDismiss: onDismiss,
        onFavoriteChanged: onFavoriteChanged,
        practiceSessionLoader: practiceSessionLoader,
      );
    }

    return LockScaffoldDrawerDrag(
      child: GrammarArticleSessionTracker(
        articleId: article.id,
        questions: article.quiz.questions,
        creditReadSeconds: !quizOnly,
        child: KeyedSubtree(
          key: const ValueKey<String>('grammar-article-screen'),
          child: body,
        ),
      ),
    );
  }
}

/// Uncut article with Practice overlaying the quiz the same way course steps do.
class _FullArticlePracticeHost extends StatefulWidget {
  const _FullArticlePracticeHost({
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.onDismiss,
    this.onFavoriteChanged,
    this.practiceSessionLoader,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final VoidCallback onDismiss;
  final ValueChanged<bool>? onFavoriteChanged;
  final GrammarPracticeSessionLoader? practiceSessionLoader;

  @override
  State<_FullArticlePracticeHost> createState() =>
      _FullArticlePracticeHostState();
}

class _FullArticlePracticeHostState extends State<_FullArticlePracticeHost> {
  List<GrammarArticleQuizQuestion>? _practiceQuestions;

  GrammarArticle _quizArticle(List<GrammarArticleQuizQuestion> questions) {
    return GrammarArticle(
      id: widget.article.id,
      title: widget.article.title,
      description: widget.article.description,
      text: widget.article.text,
      totalReadSeconds: widget.article.totalReadSeconds,
      articleRead: widget.article.articleRead,
      quiz: GrammarArticleQuiz(questions: questions),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final article = GrammarArticleInlineDragPop(
      onPop: widget.onDismiss,
      child: Material(
        color: colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GrammarArticleTopBar(
              article: widget.article,
              feature: widget.feature,
              onDismiss: widget.onDismiss,
              onFavoriteChanged: widget.onFavoriteChanged,
              showMetaChips: true,
            ),
            Expanded(
              child: GrammarArticleDrawerView(
                article: widget.article,
                feature: widget.feature,
                taggedLemmas: widget.taggedLemmas,
                isLoadingTaggedLemmas: false,
                learningLanguageCode: widget.learningLanguageCode,
                nativeLanguageCode: widget.nativeLanguageCode,
                isInlineNavigator: true,
                showHeadingTitle: true,
                showMetaChips: false,
              ),
            ),
            GrammarArticlePracticeFooter(
              article: widget.article,
              feature: widget.feature,
              taggedLemmas: widget.taggedLemmas,
              learningLanguageCode: widget.learningLanguageCode,
              nativeLanguageCode: widget.nativeLanguageCode,
              onFavoriteChanged: widget.onFavoriteChanged,
              sessionLoader: widget.practiceSessionLoader,
              onOpenPractice: (questions) {
                setState(() => _practiceQuestions = questions);
              },
            ),
          ],
        ),
      ),
    );

    final questions = _practiceQuestions;
    if (questions == null) return article;

    return Stack(
      fit: StackFit.expand,
      children: [
        article,
        GrammarArticlePagedView(
          article: _quizArticle(questions),
          feature: widget.feature,
          taggedLemmas: widget.taggedLemmas,
          learningLanguageCode: widget.learningLanguageCode,
          nativeLanguageCode: widget.nativeLanguageCode,
          onDismiss: () => setState(() => _practiceQuestions = null),
          quizOnly: true,
          quizSampleCount: questions.length,
          markReadOnFinish: false,
          onFavoriteChanged: widget.onFavoriteChanged,
        ),
      ],
    );
  }
}
