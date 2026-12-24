/// A lesson's results as the API takes them, kept on the device until the API has them.
///
/// [id] is the app's own id of the lesson (`client_lesson_id`): the API records a lesson it
/// gets twice under the same id only once, so sending again is always safe.
class PendingLesson {
  const PendingLesson({
    required this.id,
    required this.userId,
    required this.kind,
    required this.exercises,
    required this.savedAt,
    this.theoryExercises = const [],
    this.symbolExercises = const [],
    this.nativeLanguage,
  });

  final String id;
  final int userId;

  /// 'new', 'learned', 'practice' or 'all'.
  final String kind;

  /// The request's `exercises`, ready to send.
  final List<Map<String, dynamic>> exercises;
  final DateTime savedAt;

  /// The request's `theory_exercises` (answers on theory cards), ready to send.
  final List<Map<String, dynamic>> theoryExercises;

  /// The request's `symbol_exercises` (answers on symbols of a script), ready to send.
  final List<Map<String, dynamic>> symbolExercises;

  /// The lesson's own native language; null: the API takes the user's current one.
  final String? nativeLanguage;

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'kind': kind,
        'exercises': exercises,
        'saved_at': savedAt.toUtc().toIso8601String(),
        if (theoryExercises.isNotEmpty) 'theory_exercises': theoryExercises,
        if (symbolExercises.isNotEmpty) 'symbol_exercises': symbolExercises,
        if (nativeLanguage != null) 'native_language': nativeLanguage,
      };

  /// Null for anything that is not a lesson this build wrote.
  static PendingLesson? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final userId = json['user_id'];
    final kind = json['kind'];
    final exercises = json['exercises'];
    final savedAt = DateTime.tryParse('${json['saved_at']}');
    if (id is! String || userId is! int || kind is! String || exercises is! List || savedAt == null) {
      return null;
    }
    final theory = json['theory_exercises'];
    final symbols = json['symbol_exercises'];
    final native = json['native_language'];
    return PendingLesson(
      id: id,
      userId: userId,
      kind: kind,
      exercises: [
        for (final exercise in exercises)
          if (exercise is Map) Map<String, dynamic>.from(exercise),
      ],
      savedAt: savedAt,
      theoryExercises: [
        if (theory is List)
          for (final answer in theory)
            if (answer is Map) Map<String, dynamic>.from(answer),
      ],
      symbolExercises: [
        if (symbols is List)
          for (final answer in symbols)
            if (answer is Map) Map<String, dynamic>.from(answer),
      ],
      nativeLanguage: native is String && native.isNotEmpty ? native : null,
    );
  }
}
