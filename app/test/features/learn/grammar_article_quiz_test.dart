import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';

GrammarArticleQuizQuestion _mcq(String id, {required int chapter}) {
  return GrammarArticleQuizQuestion(
    id: id,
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
      _mcq('c0-a', chapter: 0),
      _mcq('c1-a', chapter: 1),
      _mcq('c2-a', chapter: 2),
    ];
    expect(
      sampleGrammarArticleQuizQuestions(few).map((q) => q.id),
      ['c0-a', 'c1-a', 'c2-a'],
    );
  });

  test('sampleGrammarArticleQuizQuestions caps at 5 and keeps chapter order', () {
    final many = [
      for (var i = 0; i < 4; i++) _mcq('c0-$i', chapter: 0),
      for (var i = 0; i < 4; i++) _mcq('c1-$i', chapter: 1),
      for (var i = 0; i < 4; i++) _mcq('c2-$i', chapter: 2),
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
      _mcq('c1-a', chapter: 1),
      _mcq('c1-b', chapter: 1),
      _mcq('c2-a', chapter: 2),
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
      ['c1-a', 'c1-b', 'c2-a'],
    );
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
}
