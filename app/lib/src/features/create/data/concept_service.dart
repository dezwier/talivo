import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/create/data/network_utils.dart';

class ConceptService {
  /// Preview a concept with cards for multiple languages using LLM generation.
  /// This does NOT save to the database - use confirmConcept to save.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> previewConcept({
    required String term,
    int? topicId,
    String? coreMeaningEn,
    required List<String> languages,
    List<String>? excludedSenses,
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
      final body = {
        'term': trimmedTerm,
        'languages': languages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      // Only include topic_id if provided
      if (topicId != null) {
        body['topic_id'] = topicId;
      }
      
      // Only include core_meaning_en if provided
      if (coreMeaningEn != null && coreMeaningEn.trim().isNotEmpty) {
        body['core_meaning_en'] = coreMeaningEn.trim();
      }
      
      // Only include excluded_senses if provided
      if (excludedSenses != null && excludedSenses.isNotEmpty) {
        body['excluded_senses'] = excludedSenses.map((sense) => sense.trim()).toList();
      }
      
      final data = await ApiClient().post('/concepts/preview', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'message': 'Preview generated successfully',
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

  /// Confirm and save a previewed concept to the database.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> confirmConcept({
    required String term,
    int? topicId,
    int? userId,
    required Map<String, dynamic> conceptData,
    required List<Map<String, dynamic>> cardsData,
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
      // Ensure conceptData only contains valid fields and types
      final cleanConceptData = <String, dynamic>{
        'description': conceptData['description'] is String 
            ? (conceptData['description'] as String).trim() 
            : conceptData['description']?.toString().trim() ?? '',
        'frequency_bucket': conceptData['frequency_bucket'] is String
            ? (conceptData['frequency_bucket'] as String).trim()
            : conceptData['frequency_bucket']?.toString().trim() ?? 'medium',
      };
      
      // Ensure cardsData only contains valid fields and types
      final cleanCardsData = cardsData.map((card) {
        final cleanCard = <String, dynamic>{};
        
        // Required fields
        cleanCard['language_code'] = card['language_code'] is String
            ? (card['language_code'] as String).trim()
            : card['language_code']?.toString().trim() ?? '';
        cleanCard['term'] = card['term'] is String
            ? (card['term'] as String).trim()
            : card['term']?.toString().trim() ?? '';
        
        // Optional fields - only include if they exist and are valid
        if (card.containsKey('ipa') && card['ipa'] != null) {
          cleanCard['ipa'] = card['ipa'] is String
              ? (card['ipa'] as String).trim()
              : card['ipa']?.toString().trim();
          if (cleanCard['ipa'] == '') cleanCard.remove('ipa');
        }
        if (card.containsKey('description') && card['description'] != null) {
          cleanCard['description'] = card['description'] is String
              ? (card['description'] as String).trim()
              : card['description']?.toString().trim();
          if (cleanCard['description'] == '') cleanCard.remove('description');
        }
        if (card.containsKey('gender') && card['gender'] != null) {
          cleanCard['gender'] = card['gender'] is String
              ? (card['gender'] as String).trim()
              : card['gender']?.toString().trim();
          if (cleanCard['gender'] == '') cleanCard.remove('gender');
        }
        if (card.containsKey('article') && card['article'] != null) {
          cleanCard['article'] = card['article'] is String
              ? (card['article'] as String).trim()
              : card['article']?.toString().trim();
          if (cleanCard['article'] == '') cleanCard.remove('article');
        }
        if (card.containsKey('plural_form') && card['plural_form'] != null) {
          cleanCard['plural_form'] = card['plural_form'] is String
              ? (card['plural_form'] as String).trim()
              : card['plural_form']?.toString().trim();
          if (cleanCard['plural_form'] == '') cleanCard.remove('plural_form');
        }
        if (card.containsKey('verb_type') && card['verb_type'] != null) {
          cleanCard['verb_type'] = card['verb_type'] is String
              ? (card['verb_type'] as String).trim()
              : card['verb_type']?.toString().trim();
          if (cleanCard['verb_type'] == '') cleanCard.remove('verb_type');
        }
        if (card.containsKey('auxiliary_verb') && card['auxiliary_verb'] != null) {
          cleanCard['auxiliary_verb'] = card['auxiliary_verb'] is String
              ? (card['auxiliary_verb'] as String).trim()
              : card['auxiliary_verb']?.toString().trim();
          if (cleanCard['auxiliary_verb'] == '') cleanCard.remove('auxiliary_verb');
        }
        if (card.containsKey('register') && card['register'] != null) {
          cleanCard['register'] = card['register'] is String
              ? (card['register'] as String).trim()
              : card['register']?.toString().trim();
          if (cleanCard['register'] == '') cleanCard.remove('register');
        }
        
        return cleanCard;
      }).toList();
      
      // Ensure term is not empty (double-check after trimming)
      if (trimmedTerm.isEmpty) {
        return {
          'success': false,
          'message': 'Term cannot be empty',
        };
      }
      
      final body = {
        'term': trimmedTerm,
        'concept': cleanConceptData,
        'cards': cleanCardsData,
      };
      
      // Only include topic_id if provided
      if (topicId != null) {
        body['topic_id'] = topicId;
      }
      
      // Only include user_id if provided
      if (userId != null) {
        body['user_id'] = userId;
      }
      
      try {
        final data = await ApiClient().post('/concepts/confirm', body: body) as Map<String, dynamic>;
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
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Create a concept with cards for multiple languages using LLM generation.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> createConcept({
    required String term,
    int? topicId,
    int? userId,
    String? coreMeaningEn,
    required List<String> languages,
    List<String>? excludedSenses,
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
      final body = {
        'term': trimmedTerm,
        'languages': languages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      // Only include topic_id if provided
      if (topicId != null) {
        body['topic_id'] = topicId;
      }
      
      // Only include user_id if provided
      if (userId != null) {
        body['user_id'] = userId;
      }
      
      // Only include core_meaning_en if provided
      if (coreMeaningEn != null && coreMeaningEn.trim().isNotEmpty) {
        body['core_meaning_en'] = coreMeaningEn.trim();
      }
      
      // Only include excluded_senses if provided
      if (excludedSenses != null && excludedSenses.isNotEmpty) {
        body['excluded_senses'] = excludedSenses.map((sense) => sense.trim()).toList();
      }
      
      final data = await ApiClient().post('/lemmas/generate', body: body) as Map<String, dynamic>;
      
      // Check if this is a job response (new async format)
      final jobIds = data['job_ids'] as List<dynamic>?;
      if (jobIds != null && jobIds.isNotEmpty) {
        // Return immediately with job IDs - don't block on polling
        return {
          'success': true,
          'message': 'Concept found and lemma generation queued',
          'data': {
            'concept': data['concept'],
            'job_ids': jobIds.cast<String>(),
            'total_jobs': jobIds.length,
          },
        };
      }
      
      // Fallback: if no job_ids, assume it's the old synchronous response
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

  /// Create a concept record with term, description, and topics (if given).
  /// This does NOT create any lemmas - use generateCardsForConcepts to create lemmas.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> createConceptOnly({
    required String term,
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
      };
      
      // Only include description if provided
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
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

      try {
        final data = await ApiClient().post('/concepts/generate-only', body: body) as Map<String, dynamic>;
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
      final data = await ApiClient().get('/concepts/daily-quota') as Map<String, dynamic>;
      final createdToday = data['created_today'] as int? ?? data['createdToday'] as int? ?? 0;
      final limit = data['limit'] as int? ?? 5;
      final remainingFromApi = data['remaining_today'] as int? ?? data['remainingToday'] as int?;
      final remainingToday = remainingFromApi ??
          (limit - createdToday).clamp(0, 0x7FFFFFFF);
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

  /// Get concepts that are missing cards for the given list of languages.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> getConceptsWithMissingLanguages({
    required List<String> languages,
    List<int>? topicIds,
    bool includeWithoutTopic = false,
    String? search,
  }) async {
    if (languages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }
    
    // Load user ID if available
    int? userId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString('current_user');
      if (userJson != null) {
        final userMap = jsonDecode(userJson) as Map<String, dynamic>;
        final user = User.fromJson(userMap);
        userId = user.id;
      }
    } catch (e) {
      // If loading user fails, continue without user_id
    }
    
    try {
      final body = <String, dynamic>{
        'languages': languages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      // Only include user_id if available
      if (userId != null) {
        body['user_id'] = userId;
      }
      
      // Add topic_ids filter if provided
      if (topicIds != null && topicIds.isNotEmpty) {
        body['topic_ids'] = topicIds;
      }
      
      // Add include_without_topic filter
      if (includeWithoutTopic) {
        body['include_without_topic'] = true;
      }
      
      // Add search filter if provided
      if (search != null && search.trim().isNotEmpty) {
        body['search'] = search.trim();
      }
      
      try {
        final data = await ApiClient().post('/concepts/missing-languages', body: body) as Map<String, dynamic>;
        return {
          'success': true,
          'message': 'Concepts retrieved successfully',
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
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }
}

