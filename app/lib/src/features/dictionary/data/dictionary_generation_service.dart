import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Service for generating descriptions for dictionary concepts.
class DictionaryGenerationService {
  /// Start generating descriptions for cards that don't have descriptions.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'task_id': String (if successful) - task ID for tracking progress
  /// - 'total_concepts': int (if successful) - total concepts that need descriptions
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> startGenerateDescriptions({
    int? userId,
  }) async {
    try {
      final path = '/flashcards/generate-descriptions${userId != null ? '?user_id=$userId' : ''}';
      final data = await ApiClient().post(path) as Map<String, dynamic>;
      return {
        'success': true,
        'task_id': data['task_id'] as String,
        'total_concepts': data['total_concepts'] as int,
        'message': data['message'] as String?,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error starting description generation: ${e.toString()}',
      };
    }
  }

  /// Get the status of a description generation task.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'task_id': String (if successful)
  /// - 'status': String (if successful) - 'running', 'completed', 'cancelled', 'failed', 'cancelling'
  /// - 'progress': Map<String, dynamic> (if successful) - progress information
  /// - 'message': String (if error or status message)
  static Future<Map<String, dynamic>> getDescriptionGenerationStatus({
    required String taskId,
  }) async {
    try {
      final data = await ApiClient().get('/flashcards/generate-descriptions/$taskId/status') as Map<String, dynamic>;
      return {
        'success': true,
        'task_id': data['task_id'] as String,
        'status': data['status'] as String,
        'progress': data['progress'] as Map<String, dynamic>,
        'message': data['message'] as String?,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error getting task status: ${e.toString()}',
      };
    }
  }
}

