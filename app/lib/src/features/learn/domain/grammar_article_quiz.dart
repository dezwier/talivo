import 'dart:math';

import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';

enum GrammarArticleQuizType { mcq, match, order, close }

enum GrammarArticleQuizKind { theory, practice }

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
    this.kind = GrammarArticleQuizKind.theory,
    this.choices = const [],
    this.correctId = '',
    this.pairs = const [],
    this.tokens = const [],
    this.correctTokens = const [],
    this.sentence = '',
    this.correctAnswer = '',
    this.liked = false,
    this.disliked = false,
    this.articleTitle = '',
    this.cefr = '',
    this.grammarCatalogId = 0,
  });

  final int id;
  final String slug;
  final int chapter;
  final GrammarArticleQuizType type;
  final GrammarArticleQuizKind kind;
  final String prompt;
  final String explain;
  final List<GrammarArticleQuizChoice> choices;
  final String correctId;
  final List<GrammarArticleQuizPair> pairs;
  final List<String> tokens;
  final List<String> correctTokens;
  final String sentence;
  final String correctAnswer;
  final bool liked;
  final bool disliked;
  final String articleTitle;
  final String cefr;
  final int grammarCatalogId;

  factory GrammarArticleQuizQuestion.fromJson(Map<String, dynamic> json) {
    final typeName = (json['type'] as String? ?? '').trim().toLowerCase();
    final type = switch (typeName) {
      'match' => GrammarArticleQuizType.match,
      'order' => GrammarArticleQuizType.order,
      'close' => GrammarArticleQuizType.close,
      _ => GrammarArticleQuizType.mcq,
    };
    final choicesJson = json['choices'] as List<dynamic>? ?? const [];
    final pairsJson = json['pairs'] as List<dynamic>? ?? const [];
    final tokensJson = json['tokens'] as List<dynamic>? ?? const [];
    final correctRaw = json['correct'];
    final correctTokens = correctRaw is List
        ? [for (final item in correctRaw) item.toString().trim()]
        : const <String>[];
    final correctAnswer = correctRaw is String ? correctRaw.trim() : '';
    return GrammarArticleQuizQuestion(
      id: _readJsonInt(json['id']),
      slug: (json['slug'] as String? ?? '').trim(),
      chapter: (json['chapter'] as num?)?.toInt() ?? 0,
      type: type,
      kind: _kindFromJson(json['kind']),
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
          if (item is Map<String, dynamic>)
            GrammarArticleQuizPair.fromJson(item),
      ],
      tokens: [for (final item in tokensJson) item.toString().trim()],
      correctTokens: correctTokens,
      sentence: (json['sentence'] as String? ?? '').trim(),
      correctAnswer: correctAnswer,
      liked: json['liked'] as bool? ?? false,
      disliked: json['disliked'] as bool? ?? false,
      articleTitle: (json['article_title'] as String? ?? '').trim(),
      cefr: (json['cefr'] as String? ?? '').trim(),
      grammarCatalogId: _readJsonInt(json['grammar_catalog_id']),
    );
  }
}

int _readJsonInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

GrammarArticleQuizKind _kindFromJson(Object? value) {
  final name = '$value'.trim().toLowerCase();
  if (name == 'practice') return GrammarArticleQuizKind.practice;
  return GrammarArticleQuizKind.theory;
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

/// Pick up to [maxCount] questions, theory first then practice.
///
/// Within each kind the result stays in chapter order. Extra slots are spread
/// across chapters; when there are more chapters than the kind's slot count,
/// a random subset is used. When both kinds exist, leftover slots go to
/// practice (5 → 2 theory + 3 practice; 10 → 5 + 5).
List<GrammarArticleQuizQuestion> sampleGrammarArticleQuizQuestions(
  List<GrammarArticleQuizQuestion> questions, {
  int maxCount = kGrammarArticleQuizSampleSize,
  Random? random,
}) {
  if (maxCount <= 0 || questions.isEmpty) return const [];

  final theory = <GrammarArticleQuizQuestion>[];
  final practice = <GrammarArticleQuizQuestion>[];
  for (final question in questions) {
    if (question.kind == GrammarArticleQuizKind.practice) {
      practice.add(question);
    } else {
      theory.add(question);
    }
  }

  final slots = _allocateKindSlots(
    maxCount: maxCount,
    theoryCount: theory.length,
    practiceCount: practice.length,
  );
  final rng = random ?? Random();
  return [
    ..._sampleQuestionsByChapter(theory, maxCount: slots.theory, random: rng),
    ..._sampleQuestionsByChapter(practice,
        maxCount: slots.practice, random: rng),
  ];
}

({int theory, int practice}) _allocateKindSlots({
  required int maxCount,
  required int theoryCount,
  required int practiceCount,
}) {
  if (maxCount <= 0) return (theory: 0, practice: 0);
  if (theoryCount <= 0) {
    return (theory: 0, practice: min(maxCount, practiceCount));
  }
  if (practiceCount <= 0) {
    return (theory: min(maxCount, theoryCount), practice: 0);
  }
  if (maxCount == 1) return (theory: 1, practice: 0);

  var theorySlots = maxCount ~/ 2;
  var practiceSlots = maxCount - theorySlots;
  if (theorySlots > theoryCount) {
    practiceSlots += theorySlots - theoryCount;
    theorySlots = theoryCount;
  }
  if (practiceSlots > practiceCount) {
    theorySlots += practiceSlots - practiceCount;
    practiceSlots = practiceCount;
    if (theorySlots > theoryCount) theorySlots = theoryCount;
  }
  return (theory: theorySlots, practice: practiceSlots);
}

List<GrammarArticleQuizQuestion> _sampleQuestionsByChapter(
  List<GrammarArticleQuizQuestion> questions, {
  required int maxCount,
  required Random random,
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

  for (final chapter in chapters) {
    byChapter[chapter]!.shuffle(random);
  }

  if (chapters.length > maxCount) {
    final chosen = List<int>.from(chapters)..shuffle(random);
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
    for (final chapter in chapters) ...byChapter[chapter]!.take(take[chapter]!),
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

/// Intro, then each chapter followed by the sampled theory quizzes on it, then
/// the sampled practice quizzes. Theory on the intro (chapter 0) or on a chapter
/// past the last one follows the first or last chapter. When [quizOnly] is
/// true, skips the article pages. Close items are practice/review only: the
/// end-of-article lesson drops them.
List<GrammarArticleFlowPage> buildGrammarArticleFlowPages({
  required GrammarArticleChapterSplit split,
  required List<GrammarArticleQuizQuestion> questions,
  int sampleCount = kGrammarArticleQuizSampleSize,
  Random? random,
  bool quizOnly = false,
}) {
  final pool = quizOnly
      ? questions
      : [
          for (final question in questions)
            if (question.type != GrammarArticleQuizType.close) question,
        ];
  final sampled = sampleGrammarArticleQuizQuestions(
    pool,
    maxCount: sampleCount,
    random: random,
  );
  if (quizOnly) {
    return [
      for (final question in sampled) GrammarArticleFlowPage.quiz(question),
    ];
  }
  final chapterCount = split.chapters.length;
  final theoryAfter = <int, List<GrammarArticleQuizQuestion>>{};
  final atEnd = <GrammarArticleQuizQuestion>[];
  for (final question in sampled) {
    if (question.kind == GrammarArticleQuizKind.practice || chapterCount == 0) {
      atEnd.add(question);
      continue;
    }
    final chapter = max(1, min(question.chapter, chapterCount));
    theoryAfter.putIfAbsent(chapter, () => []).add(question);
  }
  return [
    const GrammarArticleFlowPage.intro(),
    for (var i = 0; i < chapterCount; i++) ...[
      GrammarArticleFlowPage.chapter(split.chapters[i]),
      for (final question
          in theoryAfter[i + 1] ?? const <GrammarArticleQuizQuestion>[])
        GrammarArticleFlowPage.quiz(question),
    ],
    for (final question in atEnd) GrammarArticleFlowPage.quiz(question),
  ];
}
