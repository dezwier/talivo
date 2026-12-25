import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/data/answer_streak.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';

void main() {
  setUp(AnswerStreak.reset);
  tearDown(AnswerStreak.reset);

  test('the run goes on from the API\'s, through a lesson and into the next', () async {
    var asked = 0;
    AnswerStreak.fetch = () async {
      asked++;
      return const Streaks(answerStreak: 5);
    };
    expect(await AnswerStreak.load(), isTrue);
    expect(AnswerStreak.base, 5);
    expect(await AnswerStreak.load(), isFalse, reason: 'asked once');
    expect(asked, 1);

    AnswerStreak.start();
    expect(AnswerStreak.through([true, true]), 7);
    AnswerStreak.commit();
    expect(AnswerStreak.base, 7);

    // The next lesson: a miss ends the run, what follows starts a new one.
    AnswerStreak.start();
    expect(AnswerStreak.through([true, false, true]), 1);
    AnswerStreak.commit();
    expect(AnswerStreak.base, 1);
  });

  test('a lesson that is left counts for nothing', () {
    AnswerStreak.start();
    AnswerStreak.through([true, true, true]);
    AnswerStreak.start();
    expect(AnswerStreak.base, 0);
    expect(AnswerStreak.through([true]), 1);
  });

  test('an answer of the API from before a finished lesson is not taken', () async {
    AnswerStreak.fetch = () async {
      AnswerStreak.through([true, true]);
      AnswerStreak.commit(); // a lesson ends while the answer is under way
      return const Streaks(answerStreak: 9);
    };
    expect(await AnswerStreak.load(), isFalse);
    expect(AnswerStreak.base, 2);
  });

  test('without a connection the API is asked again at the next lesson', () async {
    AnswerStreak.fetch = () async => throw Exception('offline');
    expect(await AnswerStreak.load(), isFalse);
    AnswerStreak.fetch = () async => const Streaks(answerStreak: 3);
    expect(await AnswerStreak.load(), isTrue);
    expect(AnswerStreak.base, 3);
  });
}
