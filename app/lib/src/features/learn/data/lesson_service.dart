import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';

/// Service for lesson completion - syncing exercises and user lemma progress to backend
class LessonService {
  /// Complete a lesson by syncing exercises and user lemma updates to the backend.
  ///
  /// Args:
  ///   userId: User ID
  ///   kind: Lesson kind ('new', 'learned', or 'all')
  ///   performances: List of ExercisePerformance objects from the lesson
  ///
  /// Returns a map with:
  ///   - 'success': bool
  ///   - 'message': String (if error)
  ///   - 'created_exercises_count': int (if successful)
  ///   - 'updated_user_lemmas_count': int (if successful)
  static Future<Map<String, dynamic>> completeLesson({
    required int userId,
    required String kind,
    required List<ExercisePerformance> performances,
  }) async {
    // Filter out discovery and summary exercises
    final validPerformances = performances
        .where((p) =>
            p.exerciseType != ExerciseType.discovery &&
            p.exerciseType != ExerciseType.summary)
        .toList();

    if (validPerformances.isEmpty) {
      return {
        'success': true,
        'message': 'No exercises to sync (only discovery/summary exercises)',
        'created_exercises_count': 0,
        'updated_user_lemmas_count': 0,
      };
    }

    // Build exercises list (script-level progress requires learning script id)
    final scriptReadyPerformances = validPerformances
        .where(
          (p) => p.learningLemmaId != null && p.learningScriptId != null,
        )
        .toList();
    if (scriptReadyPerformances.isEmpty) {
      return {
        'success': true,
        'message': 'No script-tagged exercises to sync',
        'created_exercises_count': 0,
        'updated_user_lemmas_count': 0,
      };
    }

    final exercises = scriptReadyPerformances.map((p) {
      // Convert ExerciseOutcome to result string
      String result;
      switch (p.outcome) {
        case ExerciseOutcome.succeeded:
          result = 'success';
          break;
        case ExerciseOutcome.neededHints:
          result = 'hint';
          break;
        case ExerciseOutcome.failed:
          result = 'fail';
          break;
      }

      return {
        'lemma_id': p.learningLemmaId,
        'script_id': p.learningScriptId,
        'exercise_type': p.exerciseType.apiValue,
        'result': result,
        'start_time': p.startTime.toUtc().toIso8601String(),
        'end_time': p.endTime.toUtc().toIso8601String(),
      };
    }).toList();

    // Build request payload
    // Backend will handle all SRS calculations - we only need to send exercises
    final requestBody = {
      'user_id': userId,
      'kind': kind,
      'exercises': exercises,
      'user_lemmas': [], // Empty - backend calculates everything from exercises
    };

    try {
      final responseData = await ApiClient()
          .post('/lessons/complete', body: requestBody) as Map<String, dynamic>;
      return {
        'success': true,
        'message': (responseData['message'] as String?) ??
            'Lesson completed successfully',
        'created_exercises_count':
            responseData['created_exercises_count'] as int? ?? 0,
        'updated_user_lemmas_count':
            responseData['updated_user_lemmas_count'] as int? ?? 0,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error completing lesson: ${e.toString()}',
      };
    }
  }
}
