enum TheoryExerciseType {
  discovery('theory_discovery'),
  question('theory_question');

  const TheoryExerciseType(this.apiValue);
  final String apiValue;
}

enum TheoryResult {
  success('success'),
  hint('hint'),
  fail('fail');

  const TheoryResult(this.apiValue);
  final String apiValue;
}

/// One answer on a theory card: an item of `theory_exercises` of `POST /lessons/complete`.
class TheoryAnswer {
  const TheoryAnswer({
    required this.cardId,
    required this.exerciseType,
    required this.result,
    required this.startTime,
    required this.endTime,
    this.questionId,
  });

  final int cardId;
  final int? questionId;
  final TheoryExerciseType exerciseType;
  final TheoryResult result;
  final DateTime startTime;
  final DateTime endTime;

  Map<String, dynamic> toJson() => {
        'theory_card_id': cardId,
        'theory_question_id': questionId,
        'exercise_type': exerciseType.apiValue,
        'result': result.apiValue,
        'start_time': startTime.toUtc().toIso8601String(),
        'end_time': endTime.toUtc().toIso8601String(),
      };
}
