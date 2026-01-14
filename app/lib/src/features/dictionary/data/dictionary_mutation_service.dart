import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Service for updating and deleting dictionary data.
class DictionaryMutationService {
  /// Update a lemma's translation and/or description.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'card': Map<String, dynamic> (if successful) - updated lemma data
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> updateCard({
    required int cardId,
    String? translation,
    String? description,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (translation != null) {
        body['translation'] = translation;
      }
      if (description != null) {
        body['description'] = description;
      }

      final card = await ApiClient().put('/lemmas/$cardId', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'card': card,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error updating lemma: ${e.toString()}',
      };
    }
  }

  /// Delete a concept and all its associated lemmas.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> deleteConcept({
    required int conceptId,
  }) async {
    try {
      await ApiClient().delete('/concepts/$conceptId');
      return {
        'success': true,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error deleting concept: ${e.toString()}',
      };
    }
  }

  /// Update a concept's term, description, and/or topic.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'concept': Map<String, dynamic> (if successful) - updated concept data
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> updateConcept({
    required int conceptId,
    String? term,
    String? description,
    int? topicId, // Deprecated, use topicIds instead
    List<int>? topicIds,
  }) async {
    try {
      final body = <String, dynamic>{};
      // Always send term if provided (it's required for the update)
      // The term should already be trimmed by the caller, but we trim again for safety
      if (term != null) {
        body['term'] = term.trim();
      }
      if (description != null) {
        body['description'] = description;
      }
      // Send topic_ids if provided (preferred over topicId)
      if (topicIds != null) {
        body['topic_ids'] = topicIds;
      } else if (topicId != null) {
        // Backward compatibility: if topicId is provided, use it as a single-item list
        body['topic_ids'] = [topicId];
      }

      final concept = await ApiClient().put('/concepts/$conceptId', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'concept': concept,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error updating concept: ${e.toString()}',
      };
    }
  }
}

