import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz_page.dart';
import '../../support/pump_app.dart';

Widget _quiz(GrammarArticleQuizQuestion question) => localizedApp(
      GrammarArticleQuizPage(
        question: question,
        alreadySolved: false,
        onSolved: (_) {},
        bottomClearance: 24,
      ),
    );

const _mcq = GrammarArticleQuizQuestion(
  id: 1,
  chapter: 1,
  type: GrammarArticleQuizType.mcq,
  prompt: 'Choose the feminine article',
  explain: 'Use la before feminine nouns.',
  choices: [
    GrammarArticleQuizChoice(id: 'a', text: 'il'),
    GrammarArticleQuizChoice(id: 'b', text: 'la'),
  ],
  correctId: 'b',
);

const _close = GrammarArticleQuizQuestion(
  id: 2,
  chapter: 1,
  type: GrammarArticleQuizType.close,
  kind: GrammarArticleQuizKind.practice,
  prompt: 'Complete with the correct article.',
  explain: 'Use la before feminine nouns.',
  sentence: '___ casa è grande.',
  correctAnswer: 'La',
);

void main() {
  late List<bool> played;

  setUp(() {
    played = [];
    AnswerSounds.debugOnPlay = played.add;
  });
  tearDown(() => AnswerSounds.debugOnPlay = null);

  testWidgets('a wrong choice sounds wrong, the right one right',
      (tester) async {
    await tester.pumpWidget(_quiz(_mcq));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-a')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();

    expect(played, [false, true]);
  });

  testWidgets('revealing the answer plays no sound', (tester) async {
    await tester.pumpWidget(_quiz(_close));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-reveal')),
    );
    await tester.pump();

    expect(played, isEmpty);
  });
}
