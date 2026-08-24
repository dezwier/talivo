import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';

GrammarArticleQuizQuestion _mcq(int id, {required int chapter}) {
  return GrammarArticleQuizQuestion(
    id: id,
    slug: 'q$id',
    chapter: chapter,
    type: GrammarArticleQuizType.mcq,
    prompt: 'Prompt $id',
    explain: 'Explain $id',
    choices: const [
      GrammarArticleQuizChoice(id: 'a', text: 'il'),
      GrammarArticleQuizChoice(id: 'b', text: 'la'),
      GrammarArticleQuizChoice(id: 'c', text: 'i'),
      GrammarArticleQuizChoice(id: 'd', text: 'gli'),
    ],
    correctId: 'b',
  );
}

void main() {
  test('sampleGrammarArticleQuizQuestions keeps all when fewer than 5', () {
    final few = [
      _mcq(1, chapter: 0),
      _mcq(2, chapter: 1),
      _mcq(3, chapter: 2),
    ];
    expect(
      sampleGrammarArticleQuizQuestions(few).map((q) => q.id),
      [1, 2, 3],
    );
  });

  test('sampleGrammarArticleQuizQuestions caps at 5 and keeps chapter order', () {
    final many = [
      for (var i = 0; i < 4; i++) _mcq(10 + i, chapter: 0),
      for (var i = 0; i < 4; i++) _mcq(20 + i, chapter: 1),
      for (var i = 0; i < 4; i++) _mcq(30 + i, chapter: 2),
    ];
    final sampled = sampleGrammarArticleQuizQuestions(
      many,
      random: Random(1),
    );
    expect(sampled, hasLength(5));
    expect(sampled.map((q) => q.id).toSet(), hasLength(5));
    final chapters = sampled.map((q) => q.chapter).toList();
    expect(chapters, [...chapters]..sort());
    expect(chapters.toSet(), {0, 1, 2});
  });

  test('buildGrammarArticleFlowPages puts sampled quizzes after every chapter', () {
    const markdown = '''
## Forms

Le and la.

## Usage

Use it with unique nouns.
''';
    final split = splitGrammarArticleChapters(markdown);
    final questions = [
      _mcq(11, chapter: 1),
      _mcq(12, chapter: 1),
      _mcq(21, chapter: 2),
    ];
    final pages = buildGrammarArticleFlowPages(
      split: split,
      questions: questions,
      random: Random(1),
    );
    expect(pages.first.kind, GrammarArticleFlowKind.intro);
    expect(
      pages.map((p) => p.kind).toList(),
      [
        GrammarArticleFlowKind.intro,
        GrammarArticleFlowKind.chapter,
        GrammarArticleFlowKind.chapter,
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.quiz,
      ],
    );
    expect(pages[1].markdown, startsWith('## Forms'));
    expect(pages[2].markdown, startsWith('## Usage'));
    expect(
      pages.skip(3).map((p) => p.question!.id),
      [11, 12, 21],
    );
  });

  test('quiz-only flow is just sampled questions', () {
    const markdown = '## Forms\n\nLe and la.';
    final split = splitGrammarArticleChapters(markdown);
    final questions = [
      for (var i = 0; i < 12; i++) _mcq(100 + i, chapter: i % 3),
    ];
    final pages = buildGrammarArticleFlowPages(
      split: split,
      questions: questions,
      sampleCount: 10,
      quizOnly: true,
      random: Random(1),
    );
    expect(pages, hasLength(10));
    expect(pages.every((p) => p.kind == GrammarArticleFlowKind.quiz), isTrue);
  });

  test('weight none with empty bank leaves the flow unchanged', () {
    const markdown = '## Forms\n\nLe and la.';
    final split = splitGrammarArticleChapters(markdown);
    const quiz = GrammarArticleQuiz(weight: 'none');
    final pages = buildGrammarArticleFlowPages(
      split: split,
      questions: quiz.questions,
    );
    expect(
      pages.map((p) => p.kind).toList(),
      [GrammarArticleFlowKind.intro, GrammarArticleFlowKind.chapter],
    );
  });

  test('GrammarArticleQuizQuestion.fromJson reads integer id and slug', () {
    final question = GrammarArticleQuizQuestion.fromJson({
      'id': 42,
      'slug': 'it-def-art-c1-01',
      'chapter': 1,
      'type': 'mcq',
      'prompt': 'Which form is feminine?',
      'explain': 'la is feminine singular.',
      'choices': [
        {'id': 'a', 'text': 'il'},
        {'id': 'b', 'text': 'la'},
        {'id': 'c', 'text': 'i'},
        {'id': 'd', 'text': 'gli'},
      ],
      'correct_id': 'b',
    });
    expect(question.id, 42);
    expect(question.slug, 'it-def-art-c1-01');
    expect(question.correctId, 'b');
  });
}
