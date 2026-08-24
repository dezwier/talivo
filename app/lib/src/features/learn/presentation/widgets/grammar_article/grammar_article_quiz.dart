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
    this.slug = '',
    this.choices = const [],
    this.correctId = '',
    this.pairs = const [],
    this.tokens = const [],
    this.correctTokens = const [],
  });

  final int id;
  final String slug;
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
      id: _readJsonInt(json['id']),
      slug: (json['slug'] as String? ?? '').trim(),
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

int _readJsonInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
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

/// How many quiz items the paged course flow shows after the article.
const kGrammarArticleQuizSampleSize = 5;

/// Pick up to [maxCount] questions across all chapters.
///
/// Result stays in chapter order. Extra slots are spread across chapters;
/// when there are more chapters than [maxCount], a random subset is used.
List<GrammarArticleQuizQuestion> sampleGrammarArticleQuizQuestions(
  List<GrammarArticleQuizQuestion> questions, {
  int maxCount = kGrammarArticleQuizSampleSize,
  Random? random,
}) {
  if (maxCount <= 0 || questions.isEmpty) return const [];

  final byChapter = <int, List<GrammarArticleQuizQuestion>>{};
  for (final question in questions) {
    byChapter.putIfAbsent(question.chapter, () => []).add(question);
  }
  final chapters = byChapter.keys.toList()..sort();

  if (questions.length <= maxCount) {
    return [for (final chapter in chapters) ...byChapter[chapter]!];
  }

  final rng = random ?? Random();
  for (final chapter in chapters) {
    byChapter[chapter]!.shuffle(rng);
  }

  if (chapters.length > maxCount) {
    final chosen = List<int>.from(chapters)..shuffle(rng);
    final selected = chosen.take(maxCount).toList()..sort();
    return [for (final chapter in selected) byChapter[chapter]!.first];
  }

  final take = {for (final chapter in chapters) chapter: 0};
  var remaining = maxCount;
  while (remaining > 0) {
    var progressed = false;
    for (final chapter in chapters) {
      if (remaining <= 0) break;
      if (take[chapter]! >= byChapter[chapter]!.length) continue;
      take[chapter] = take[chapter]! + 1;
      remaining--;
      progressed = true;
    }
    if (!progressed) break;
  }

  return [
    for (final chapter in chapters)
      ...byChapter[chapter]!.take(take[chapter]!),
  ];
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

/// Intro, every chapter, then sampled quizzes in chapter order.
/// When [quizOnly] is true, skips the article pages.
List<GrammarArticleFlowPage> buildGrammarArticleFlowPages({
  required GrammarArticleChapterSplit split,
  required List<GrammarArticleQuizQuestion> questions,
  int sampleCount = kGrammarArticleQuizSampleSize,
  Random? random,
  bool quizOnly = false,
}) {
  final sampled = sampleGrammarArticleQuizQuestions(
    questions,
    maxCount: sampleCount,
    random: random,
  );
  if (quizOnly) {
    return [
      for (final question in sampled) GrammarArticleFlowPage.quiz(question),
    ];
  }
  return [
    const GrammarArticleFlowPage.intro(),
    for (final markdown in split.chapters)
      GrammarArticleFlowPage.chapter(markdown),
    for (final question in sampled) GrammarArticleFlowPage.quiz(question),
  ];
}
