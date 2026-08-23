import 'dart:math';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';

enum GrammarArticleQuizType { mcq, match, order }

class GrammarArticleQuizChoice {
  const GrammarArticleQuizChoice({required this.id, required this.text});

  final String id;
  final String text;

  factory GrammarArticleQuizChoice.fromJson(Map<String, dynamic> json) {
    return GrammarArticleQuizChoice(
      id: (json['id'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
    );
  }
}

class GrammarArticleQuizPair {
  const GrammarArticleQuizPair({required this.left, required this.right});

  final String left;
  final String right;

  factory GrammarArticleQuizPair.fromJson(Map<String, dynamic> json) {
    return GrammarArticleQuizPair(
      left: (json['left'] as String? ?? '').trim(),
      right: (json['right'] as String? ?? '').trim(),
    );
  }
}

class GrammarArticleQuizQuestion {
  const GrammarArticleQuizQuestion({
    required this.id,
    required this.chapter,
    required this.type,
    required this.prompt,
    required this.explain,
    this.choices = const [],
    this.correctId = '',
    this.pairs = const [],
    this.tokens = const [],
    this.correctTokens = const [],
  });

  final String id;
  final int chapter;
  final GrammarArticleQuizType type;
  final String prompt;
  final String explain;
  final List<GrammarArticleQuizChoice> choices;
  final String correctId;
  final List<GrammarArticleQuizPair> pairs;
  final List<String> tokens;
  final List<String> correctTokens;

  factory GrammarArticleQuizQuestion.fromJson(Map<String, dynamic> json) {
    final typeName = (json['type'] as String? ?? '').trim().toLowerCase();
    final type = switch (typeName) {
      'match' => GrammarArticleQuizType.match,
      'order' => GrammarArticleQuizType.order,
      _ => GrammarArticleQuizType.mcq,
    };
    final choicesJson = json['choices'] as List<dynamic>? ?? const [];
    final pairsJson = json['pairs'] as List<dynamic>? ?? const [];
    final tokensJson = json['tokens'] as List<dynamic>? ?? const [];
    final correctJson = json['correct'] as List<dynamic>? ?? const [];
    return GrammarArticleQuizQuestion(
      id: (json['id'] as String? ?? '').trim(),
      chapter: (json['chapter'] as num?)?.toInt() ?? 0,
      type: type,
      prompt: (json['prompt'] as String? ?? '').trim(),
      explain: (json['explain'] as String? ?? '').trim(),
      choices: [
        for (final item in choicesJson)
          if (item is Map<String, dynamic>)
            GrammarArticleQuizChoice.fromJson(item),
      ],
      correctId: (json['correct_id'] as String? ?? '').trim(),
      pairs: [
        for (final item in pairsJson)
          if (item is Map<String, dynamic>) GrammarArticleQuizPair.fromJson(item),
      ],
      tokens: [for (final item in tokensJson) item.toString().trim()],
      correctTokens: [for (final item in correctJson) item.toString().trim()],
    );
  }
}

class GrammarArticleQuiz {
  const GrammarArticleQuiz({
    this.weight = 'none',
    this.questions = const [],
  });

  final String weight;
  final List<GrammarArticleQuizQuestion> questions;

  static const empty = GrammarArticleQuiz();

  bool get isEmpty => questions.isEmpty;

  factory GrammarArticleQuiz.fromJson(Object? raw) {
    if (raw is! Map) return empty;
    final map = Map<String, dynamic>.from(raw);
    final questionsJson = map['questions'] as List<dynamic>? ?? const [];
    return GrammarArticleQuiz(
      weight: (map['weight'] as String? ?? 'none').trim(),
      questions: [
        for (final item in questionsJson)
          if (item is Map<String, dynamic>)
            GrammarArticleQuizQuestion.fromJson(item),
      ],
    );
  }
}

/// Pick up to [maxCount] questions for [chapter], shuffled once.
List<GrammarArticleQuizQuestion> sampleGrammarArticleQuizQuestions(
  List<GrammarArticleQuizQuestion> questions, {
  required int chapter,
  int maxCount = 3,
  Random? random,
}) {
  final pool = [
    for (final question in questions)
      if (question.chapter == chapter) question,
  ];
  if (pool.length <= maxCount) return List<GrammarArticleQuizQuestion>.from(pool);
  final shuffled = List<GrammarArticleQuizQuestion>.from(pool);
  shuffled.shuffle(random ?? Random());
  return shuffled.take(maxCount).toList();
}

enum GrammarArticleFlowKind { intro, chapter, quiz }

class GrammarArticleFlowPage {
  const GrammarArticleFlowPage.intro()
      : kind = GrammarArticleFlowKind.intro,
        markdown = null,
        question = null;

  const GrammarArticleFlowPage.chapter(this.markdown)
      : kind = GrammarArticleFlowKind.chapter,
        question = null;

  const GrammarArticleFlowPage.quiz(this.question)
      : kind = GrammarArticleFlowKind.quiz,
        markdown = null;

  final GrammarArticleFlowKind kind;
  final String? markdown;
  final GrammarArticleQuizQuestion? question;
}

/// Intro, optional chapter-0 quizzes, then each chapter followed by its sampled quizzes.
List<GrammarArticleFlowPage> buildGrammarArticleFlowPages({
  required GrammarArticleChapterSplit split,
  required List<GrammarArticleQuizQuestion> questions,
  int samplePerChapter = 3,
  Random? random,
}) {
  final rng = random ?? Random();
  final pages = <GrammarArticleFlowPage>[
    const GrammarArticleFlowPage.intro(),
    for (final question in sampleGrammarArticleQuizQuestions(
      questions,
      chapter: 0,
      maxCount: samplePerChapter,
      random: rng,
    ))
      GrammarArticleFlowPage.quiz(question),
  ];
  for (var i = 0; i < split.chapters.length; i++) {
    pages.add(GrammarArticleFlowPage.chapter(split.chapters[i]));
    for (final question in sampleGrammarArticleQuizQuestions(
      questions,
      chapter: i + 1,
      maxCount: samplePerChapter,
      random: rng,
    )) {
      pages.add(GrammarArticleFlowPage.quiz(question));
    }
  }
  return pages;
}
