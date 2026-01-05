import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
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
    final validPerformances = performances.where((p) => 
      p.exerciseType != ExerciseType.discovery && 
      p.exerciseType != ExerciseType.summary
    ).toList();

    if (validPerformances.isEmpty) {
      return {
        'success': true,
        'message': 'No exercises to sync (only discovery/summary exercises)',
        'created_exercises_count': 0,
        'updated_user_lemmas_count': 0,
      };
    }

    // Build exercises list
    final exercises = validPerformances.map((p) {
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

    final url = Uri.parse('${ApiConfig.apiBaseUrl}/lessons/complete');

    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'message': (responseData['message'] as String?) ?? 'Lesson completed successfully',
          'created_exercises_count': responseData['created_exercises_count'] as int? ?? 0,
          'updated_user_lemmas_count': responseData['updated_user_lemmas_count'] as int? ?? 0,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to complete lesson',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Error completing lesson: ${e.toString()}',
      };
    }
  }
}

