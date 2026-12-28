import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/utils/text_utils.dart';

class ConceptService {
  /// Create a concept record with term, description, and topics (if given).
  /// This does NOT create any lemmas - use generateCardsForConcepts to create lemmas.
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> createConceptOnly({
    required String term,
    required CardKind kind,
    String? description,
    String? attribution,
    int? topicId, // Deprecated, use topicIds instead
    List<int>? topicIds,
    int? userId,
    DateTime? photoCreatedAt,
  }) async {
    // Validate term is not empty
    final trimmedTerm = term.trim();
    if (trimmedTerm.isEmpty) {
      return {
        'success': false,
        'message': 'Term cannot be empty',
      };
    }

    try {
      final body = <String, dynamic>{
        'term': trimmedTerm,
        'kind': kind.apiValue,
      };

      // Only include description if provided
      if (description != null && description.trim().isNotEmpty) {
        body['description'] =
            normalizedDescriptionText(description.trim()) ?? description.trim();
      }
      if (attribution != null && attribution.trim().isNotEmpty) {
        body['attribution'] = attribution.trim();
      }

      // Use topicIds if provided, otherwise fall back to topicId for backward compatibility
      if (topicIds != null && topicIds.isNotEmpty) {
        body['topic_ids'] = topicIds;
      } else if (topicId != null) {
        body['topic_ids'] = [topicId];
      }

      // Only include user_id if provided
      if (userId != null) {
        body['user_id'] = userId;
      }

      if (photoCreatedAt != null) {
        body['photo_created_at'] = photoCreatedAt.toUtc().toIso8601String();
      }

      final data = await ApiClient().post('/concepts/generate-only', body: body)
          as Map<String, dynamic>;
      return {
        'success': true,
        'message': 'Concept created successfully',
        'data': data,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Get daily concept creation quota (server UTC).
  /// Returns created_today, limit, remaining_today.
  /// Accepts snake_case or camelCase keys. If remaining_today is missing, derives as max(0, limit - created_today).
  static Future<Map<String, dynamic>> getDailyQuota() async {
    try {
      final data = await ApiClient().get('/concepts/daily-quota')
          as Map<String, dynamic>;
      final createdToday =
          data['created_today'] as int? ?? data['createdToday'] as int? ?? 0;
      final limit = data['limit'] as int? ?? 5;
      final remainingFromApi =
          data['remaining_today'] as int? ?? data['remainingToday'] as int?;
      final remainingToday =
          remainingFromApi ?? (limit - createdToday).clamp(0, 0x7FFFFFFF);
      return {
        'success': true,
        'data': {
          'created_today': createdToday,
          'limit': limit,
          'remaining_today': remainingToday,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': NetworkUtils.formatNetworkError(e)};
    }
  }

  /// Card-setup progress for a freshly created concept. `ApiException` is left
  /// to propagate so pollers can treat a 404 as "not ready yet" rather than a
  /// failure.
  static Future<Map<String, dynamic>?> getCardSetupStatus(int conceptId) async {
    return await ApiClient().get('/concepts/$conceptId/card-setup-status')
        as Map<String, dynamic>?;
  }
}
