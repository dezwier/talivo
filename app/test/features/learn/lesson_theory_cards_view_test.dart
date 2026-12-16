import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_theory_cards_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import '../../support/pump_app.dart';
import '../course/theory_card_fixtures.dart';

TheoryCard _card(int id) => TheoryCard.fromJson({...questionFirstJson(), 'id': id});

void main() {
  setUp(() => AnswerSounds.debugOnPlay = (_) {});
  tearDown(() => AnswerSounds.debugOnPlay = null);

  testWidgets('the lesson asks its theory cards one by one and hands every answer to the lesson',
      (tester) async {
    final answers = <TheoryAnswer>[];
    var finished = 0;
    await pumpLocalizedApp(
      tester,
      LessonTheoryCardsView(
        cards: [_card(1), _card(2)],
        onAnswer: answers.add,
        onFinished: () => finished++,
        onDismiss: () {},
      ),
      size: const Size(500, 2400),
    );
    await tester.pumpAndSettle();
    expect(find.text('Course (1/2)'), findsOneWidget);
    expect(find.byType(TheoryQuestionView), findsOneWidget);

    await tester.tap(find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.pumpAndSettle();
    expect(find.text('Course (2/2)'), findsOneWidget);
    expect(finished, 0);

    await tester.tap(find.byKey(ValueKey(TheoryQuestionView.choiceKey('a'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.pumpAndSettle();

    expect(finished, 1);
    expect([for (final answer in answers) answer.cardId], [1, 2]);
    expect([for (final answer in answers) answer.result], [TheoryResult.success, TheoryResult.fail]);
    expect(answers.every((answer) => answer.exerciseType == TheoryExerciseType.question), isTrue);
  });
}
