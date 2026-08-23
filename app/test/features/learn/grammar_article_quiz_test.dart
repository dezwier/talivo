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
  test('sampleGrammarArticleQuizQuestions keeps 1–2 and caps at 3', () {
    final one = [_mcq('c1-a', chapter: 1)];
    expect(
      sampleGrammarArticleQuizQuestions(one, chapter: 1),
      hasLength(1),
    );

    final two = [_mcq('c1-a', chapter: 1), _mcq('c1-b', chapter: 1)];
    expect(
      sampleGrammarArticleQuizQuestions(two, chapter: 1),
      hasLength(2),
    );

    final many = [
      for (var i = 0; i < 10; i++) _mcq('c1-$i', chapter: 1),
    ];
    final sampled = sampleGrammarArticleQuizQuestions(
      many,
      chapter: 1,
      random: Random(1),
    );
    expect(sampled, hasLength(3));
    expect(sampled.map((q) => q.id).toSet(), hasLength(3));
  });

  test('buildGrammarArticleFlowPages inserts sampled quizzes after each chapter', () {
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
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.chapter,
        GrammarArticleFlowKind.quiz,
      ],
    );
    expect(pages[1].markdown, startsWith('## Forms'));
    expect(pages[4].markdown, startsWith('## Usage'));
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
