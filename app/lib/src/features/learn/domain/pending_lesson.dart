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
  });

  final String id;
  final int userId;

  /// 'new', 'learned', 'practice' or 'all'.
  final String kind;

  /// The request's `exercises`, ready to send.
  final List<Map<String, dynamic>> exercises;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'kind': kind,
        'exercises': exercises,
        'saved_at': savedAt.toUtc().toIso8601String(),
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
    return PendingLesson(
      id: id,
      userId: userId,
      kind: kind,
      exercises: [
        for (final exercise in exercises)
          if (exercise is Map) Map<String, dynamic>.from(exercise),
      ],
      savedAt: savedAt,
    );
  }
}
