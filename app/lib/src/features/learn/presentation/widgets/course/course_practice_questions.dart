import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';

/// Pool quiz items from [articles], treating each article as one chapter so
/// sampling spreads across the preceding article group.
List<GrammarArticleQuizQuestion> collectCoursePracticeQuestions(
  List<GrammarArticle> articles,
) {
  final questions = <GrammarArticleQuizQuestion>[];
  for (var i = 0; i < articles.length; i++) {
    for (final question in articles[i].quiz.questions) {
      questions.add(
        GrammarArticleQuizQuestion(
          id: question.id,
          slug: question.slug,
          chapter: i + 1,
          type: question.type,
          kind: question.kind,
          prompt: question.prompt,
          explain: question.explain,
          choices: question.choices,
          correctId: question.correctId,
          pairs: question.pairs,
          tokens: question.tokens,
          correctTokens: question.correctTokens,
          sentence: question.sentence,
          correctAnswer: question.correctAnswer,
          liked: question.liked,
          disliked: question.disliked,
          articleTitle: question.articleTitle.trim().isNotEmpty
              ? question.articleTitle
              : articles[i].title,
          cefr: question.cefr,
          grammarCatalogId: question.grammarCatalogId > 0
              ? question.grammarCatalogId
              : articles[i].id,
        ),
      );
    }
  }
  return questions;
}

Future<List<GrammarArticleQuizQuestion>> loadCoursePracticeQuestions({
  required List<GrammarCatalogFeature> features,
  required String nativeLanguageCode,
}) async {
  final loaded = await Future.wait([
    for (final feature in features)
      _tryLoadArticle(
        grammarCatalogId: feature.id,
        nativeLanguageCode: nativeLanguageCode,
      ),
  ]);
  return collectCoursePracticeQuestions([
    for (final article in loaded)
      if (article != null) article,
  ]);
}

Future<GrammarArticle?> _tryLoadArticle({
  required int grammarCatalogId,
  required String nativeLanguageCode,
}) async {
  try {
    return await GrammarCatalogService.getArticle(
      grammarCatalogId: grammarCatalogId,
      nativeLanguageCode: nativeLanguageCode,
    );
  } catch (_) {
    return null;
  }
}
