import 'dart:math';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_questions.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_button.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:flutter_test/flutter_test.dart';

GrammarArticleQuizQuestion _mcq(
  int id, {
  required int chapter,
  GrammarArticleQuizKind kind = GrammarArticleQuizKind.theory,
}) {
  return GrammarArticleQuizQuestion(
    id: id,
    slug: 'q$id',
    chapter: chapter,
    type: GrammarArticleQuizType.mcq,
    kind: kind,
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

GrammarArticleQuizQuestion _close(
  int id, {
  required int chapter,
}) {
  return GrammarArticleQuizQuestion(
    id: id,
    slug: 'q$id',
    chapter: chapter,
    type: GrammarArticleQuizType.close,
    kind: GrammarArticleQuizKind.practice,
    prompt: 'Complete with the correct article.',
    explain: 'la is feminine singular.',
    sentence: '___ casa è grande.',
    correctAnswer: 'La',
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

  test('sampleGrammarArticleQuizQuestions caps at 5 and keeps chapter order',
      () {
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

  test('buildGrammarArticleFlowPages puts each theory quiz after its chapter',
      () {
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
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.quiz,
        GrammarArticleFlowKind.chapter,
        GrammarArticleFlowKind.quiz,
      ],
    );
    expect(pages[1].markdown, startsWith('## Forms'));
    expect(pages[4].markdown, startsWith('## Usage'));
    expect(
      [
        for (final p in pages)
          if (p.kind == GrammarArticleFlowKind.quiz) p.question!.id,
      ],
      [11, 12, 21],
    );
  });

  test('lesson flow keeps practice for the end and intro theory after part 1',
      () {
    const markdown = '## Forms\n\nLe and la.\n\n## Usage\n\nUnique nouns.';
    final pages = buildGrammarArticleFlowPages(
      split: splitGrammarArticleChapters(markdown),
      questions: [
        _mcq(1, chapter: 0),
        _mcq(2, chapter: 2),
        _mcq(3, chapter: 1, kind: GrammarArticleQuizKind.practice),
      ],
      random: Random(1),
    );
    expect(
      [
        for (final p in pages)
          p.kind == GrammarArticleFlowKind.quiz
              ? 'q${p.question!.id}'
              : p.kind.name,
      ],
      ['intro', 'chapter', 'q1', 'chapter', 'q2', 'q3'],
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

  test('lesson flow excludes close questions', () {
    const markdown = '## Forms\n\nLe and la.';
    final split = splitGrammarArticleChapters(markdown);
    final pages = buildGrammarArticleFlowPages(
      split: split,
      questions: [
        _mcq(1, chapter: 1),
        _close(2, chapter: 1),
        _mcq(3, chapter: 1, kind: GrammarArticleQuizKind.practice),
      ],
    );
    final quizTypes = [
      for (final page in pages)
        if (page.kind == GrammarArticleFlowKind.quiz) page.question!.type,
    ];
    expect(quizTypes, isNot(contains(GrammarArticleQuizType.close)));
    expect(quizTypes.toSet(), {GrammarArticleQuizType.mcq});
  });

  test('quiz-only flow includes close questions', () {
    const markdown = '## Forms\n\nLe and la.';
    final split = splitGrammarArticleChapters(markdown);
    final pages = buildGrammarArticleFlowPages(
      split: split,
      questions: [_close(2, chapter: 1), _mcq(1, chapter: 1)],
      quizOnly: true,
    );
    expect(
      pages.map((p) => p.question!.type),
      contains(GrammarArticleQuizType.close),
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
      'article_title': 'Italian definite articles',
      'cefr': 'A1',
    });
    expect(question.id, 42);
    expect(question.slug, 'it-def-art-c1-01');
    expect(question.correctId, 'b');
    expect(question.kind, GrammarArticleQuizKind.theory);
    expect(question.articleTitle, 'Italian definite articles');
    expect(question.cefr, 'A1');
  });

  test('GrammarArticleQuizQuestion.fromJson reads practice kind', () {
    final question = GrammarArticleQuizQuestion.fromJson({
      'id': 7,
      'chapter': 1,
      'type': 'order',
      'kind': 'practice',
      'prompt': 'Put the words in order.',
      'explain': 'Article before noun.',
      'tokens': ['la', 'casa'],
      'correct': ['la', 'casa'],
    });
    expect(question.kind, GrammarArticleQuizKind.practice);
    expect(question.grammarCatalogId, 0);
  });

  test('GrammarArticleQuizQuestion.fromJson reads close sentence and answer',
      () {
    final question = GrammarArticleQuizQuestion.fromJson({
      'id': 9,
      'chapter': 1,
      'type': 'close',
      'kind': 'practice',
      'prompt': 'Complete with the correct article.',
      'explain': 'la is feminine singular.',
      'sentence': '___ casa è grande.',
      'correct': 'La',
    });
    expect(question.type, GrammarArticleQuizType.close);
    expect(question.kind, GrammarArticleQuizKind.practice);
    expect(question.sentence, '___ casa è grande.');
    expect(question.correctAnswer, 'La');
    expect(question.correctTokens, isEmpty);
  });

  test('GrammarArticleQuizQuestion.fromJson reads grammar_catalog_id', () {
    final question = GrammarArticleQuizQuestion.fromJson({
      'id': 7,
      'chapter': 1,
      'type': 'mcq',
      'grammar_catalog_id': 42,
      'prompt': 'Which form?',
      'explain': 'la',
      'choices': [
        {'id': 'a', 'text': 'il'},
        {'id': 'b', 'text': 'la'},
      ],
      'correct_id': 'b',
    });
    expect(question.grammarCatalogId, 42);
  });

  test('startPracticeSession matches the Practice footer loader typedef', () {
    const GrammarPracticeSessionLoader loader =
        GrammarCatalogService.startPracticeSession;
    expect(loader, isNotNull);
  });

  test('admin article actions match footer loader typedefs', () {
    const GrammarArticleRegenerator regen =
        GrammarCatalogService.regenerateArticle;
    const GrammarPracticeTopUpLoader topUp =
        GrammarCatalogService.generatePracticeQuestions;
    expect(regen, isNotNull);
    expect(topUp, isNotNull);
  });

  test('GrammarPracticeSession.fromJson reads ready questions', () {
    final session = GrammarPracticeSession.fromJson({
      'status': 'ready',
      'questions': [
        {
          'id': 11,
          'kind': 'practice',
          'type': 'mcq',
          'chapter': 1,
          'prompt': 'Which form is feminine?',
          'explain': 'la',
          'choices': [
            {'id': 'a', 'text': 'il'},
            {'id': 'b', 'text': 'la'},
            {'id': 'c', 'text': 'i'},
            {'id': 'd', 'text': 'gli'},
          ],
          'correct_id': 'b',
        },
      ],
    });
    expect(session.isReady, isTrue);
    expect(session.questions, hasLength(1));
    expect(session.questions.first.kind, GrammarArticleQuizKind.practice);
  });

  test(
      'sampleGrammarArticleQuizQuestions orders theory then practice by chapter',
      () {
    final mixed = [
      _mcq(1, chapter: 2),
      _mcq(2, chapter: 0, kind: GrammarArticleQuizKind.practice),
      _mcq(3, chapter: 1),
    ];
    expect(
      sampleGrammarArticleQuizQuestions(mixed).map((q) => q.id),
      [3, 1, 2],
    );
  });

  test('sampleGrammarArticleQuizQuestions splits leftover slots to practice',
      () {
    final many = [
      for (var i = 0; i < 4; i++) _mcq(10 + i, chapter: i % 3),
      for (var i = 0; i < 4; i++)
        _mcq(20 + i, chapter: i % 3, kind: GrammarArticleQuizKind.practice),
    ];
    final sampled = sampleGrammarArticleQuizQuestions(
      many,
      random: Random(1),
    );
    expect(sampled, hasLength(5));
    expect(
      sampled.take(2).every((q) => q.kind == GrammarArticleQuizKind.theory),
      isTrue,
    );
    expect(
      sampled.skip(2).every((q) => q.kind == GrammarArticleQuizKind.practice),
      isTrue,
    );
    final theoryChapters = sampled.take(2).map((q) => q.chapter).toList();
    final practiceChapters = sampled.skip(2).map((q) => q.chapter).toList();
    expect(theoryChapters, [...theoryChapters]..sort());
    expect(practiceChapters, [...practiceChapters]..sort());
  });

  test('collectCoursePracticeQuestions copies kind and remaps chapter', () {
    final articles = [
      GrammarArticle(
        id: 1,
        title: 'A',
        description: '',
        text: '## Forms\n\nLa.',
        quiz: GrammarArticleQuiz(
          questions: [
            _mcq(11, chapter: 3, kind: GrammarArticleQuizKind.practice),
            _close(12, chapter: 2),
          ],
        ),
      ),
      GrammarArticle(
        id: 2,
        title: 'B',
        description: '',
        text: '## Usage\n\nUse it.',
        quiz: GrammarArticleQuiz(
          questions: [
            _mcq(21, chapter: 1),
          ],
        ),
      ),
    ];
    final pooled = collectCoursePracticeQuestions(articles);
    expect(pooled.map((q) => q.chapter), [1, 1, 2]);
    expect(pooled.map((q) => q.kind), [
      GrammarArticleQuizKind.practice,
      GrammarArticleQuizKind.practice,
      GrammarArticleQuizKind.theory,
    ]);
    expect(pooled.map((q) => q.articleTitle), ['A', 'A', 'B']);
    expect(pooled.map((q) => q.grammarCatalogId), [1, 1, 2]);
    expect(pooled[1].type, GrammarArticleQuizType.close);
    expect(pooled[1].sentence, '___ casa è grande.');
    expect(pooled[1].correctAnswer, 'La');
  });
}
