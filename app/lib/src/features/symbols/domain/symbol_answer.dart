/// What a symbol exercise asks, as `POST /lessons/complete` names it.
enum SymbolExerciseType {
  discovery('symbol_discovery'),
  match('symbol_match'),
  trace('symbol_trace'),
  draw('symbol_draw');

  const SymbolExerciseType(this.apiValue);
  final String apiValue;
}

/// One answer on a symbol: an item of `symbol_exercises` of `POST /lessons/complete`.
class SymbolAnswer {
  const SymbolAnswer({
    required this.languageCode,
    required this.symbolKey,
    required this.exerciseType,
    required this.result,
    required this.startTime,
    required this.endTime,
  });

  final String languageCode;
  final String symbolKey;
  final SymbolExerciseType exerciseType;

  /// `success`, `hint` or `fail`.
  final String result;
  final DateTime startTime;
  final DateTime endTime;

  bool get succeeded => result == 'success';

  Map<String, dynamic> toJson() => {
        'language_code': languageCode,
        'symbol_key': symbolKey,
        'exercise_type': exerciseType.apiValue,
        'result': result,
        'start_time': startTime.toUtc().toIso8601String(),
        'end_time': endTime.toUtc().toIso8601String(),
      };
}
