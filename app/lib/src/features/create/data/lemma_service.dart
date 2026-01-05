import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/create/data/network_utils.dart';

class LemmaService {
  /// Generate a lemma for a term and target language using LLM.
  /// If conceptId is provided, the lemma will be saved as a lemma in the database.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful) - contains the lemma data
  static Future<Map<String, dynamic>> generateLemma({
    required String term,
    required String targetLanguage,
    String? description,
    String? partOfSpeech,
    int? conceptId,
  }) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/lemma/generate');
    
    try {
      final body = <String, dynamic>{
        'term': term.trim(),
        'target_language': targetLanguage.toLowerCase(),
      };
      
      // Only include description if provided
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
      }
      
      // Only include part_of_speech if provided
      if (partOfSpeech != null && partOfSpeech.trim().isNotEmpty) {
        body['part_of_speech'] = partOfSpeech.trim();
      }
      
      // Only include concept_id if provided (will save lemma to database)
      if (conceptId != null) {
        body['concept_id'] = conceptId;
      }
      
      print('=== FLASHCARD SERVICE REQUEST (generateLemma) ===');
      print('URL: $url');
      print('Request body: ${jsonEncode(body)}');
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      print('=== FLASHCARD SERVICE RESPONSE (generateLemma) ===');
      print('Status code: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        
        print('Parsed data: $data');
        
        // Check if this is a job response (new async format)
        final jobId = data['job_id'] as String?;
        if (jobId != null) {
          // Poll for job completion
          return await _pollForJobCompletion(jobId);
        }
        
        // Fallback: if no job_id, assume it's the old synchronous response
        return {
          'success': true,
          'message': 'Lemma generated successfully',
          'data': data,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        print('Returning failure with status code error: ${error['detail']}');
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to generate lemma',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Generate lemmas for multiple languages using the batch endpoint.
  /// This is more efficient as it sends the system instruction once.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> generateLemmasBatch({
    required String term,
    required List<String> targetLanguages,
    String? description,
    String? partOfSpeech,
    int? conceptId,
  }) async {
    if (targetLanguages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }
    
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/lemma/generate-batch');
    
    try {
      final body = <String, dynamic>{
        'term': term.trim(),
        'target_languages': targetLanguages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      // Only include description if provided
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
      }
      
      // Only include part_of_speech if provided
      if (partOfSpeech != null && partOfSpeech.trim().isNotEmpty) {
        body['part_of_speech'] = partOfSpeech.trim();
      }
      
      // Only include concept_id if provided (will save cards to database)
      if (conceptId != null) {
        body['concept_id'] = conceptId;
      }
      
      print('=== FLASHCARD SERVICE REQUEST (generateLemmasBatch) ===');
      print('URL: $url');
      print('Request body: ${jsonEncode(body)}');
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      print('=== FLASHCARD SERVICE RESPONSE (generateLemmasBatch) ===');
      print('Status code: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        
        print('Parsed data: $data');
        
        final lemmas = data['lemmas'] as List<dynamic>? ?? [];
        final totalTokenUsage = data['total_token_usage'] as Map<String, dynamic>?;
        
        return {
          'success': true,
          'message': 'Lemmas generated successfully',
          'data': {
            'lemmas': lemmas,
            'total_token_usage': totalTokenUsage,
            'lemmas_created': lemmas.length,
            'session_cost_usd': (totalTokenUsage?['cost_usd'] as num?)?.toDouble() ?? 0.0,
          },
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        print('Returning failure with status code error: ${error['detail']}');
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to generate lemmas',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Generate cards for a single concept using LLM.
  /// Uses the batch endpoint for multiple languages (more efficient).
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> generateCardsForConcept({
    required int conceptId,
    required List<String> languages,
  }) async {
    if (languages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }
    
    // First, get the concept to get term, description, and part_of_speech
    final conceptUrl = Uri.parse('${ApiConfig.apiBaseUrl}/concepts/$conceptId');
    Map<String, dynamic>? conceptData;
    
    try {
      final conceptResponse = await http.get(conceptUrl);
      if (conceptResponse.statusCode == 200) {
        conceptData = jsonDecode(conceptResponse.body) as Map<String, dynamic>;
      } else {
        return {
          'success': false,
          'message': 'Failed to fetch concept data',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to fetch concept: ${e.toString()}',
      };
    }
    
    final term = conceptData['term'] as String?;
    final description = conceptData['description'] as String?;
    final partOfSpeech = conceptData['part_of_speech'] as String?;
    
    if (term == null || term.isEmpty) {
      return {
        'success': false,
        'message': 'Concept term is missing',
      };
    }
    
    // Use batch endpoint for multiple languages (more efficient)
    return await generateLemmasBatch(
      term: term,
      targetLanguages: languages,
      description: description,
      partOfSpeech: partOfSpeech,
      conceptId: conceptId,
    );
  }

  /// Generate cards for concepts using LLM.
  /// Now uses background queue - polls for job completion.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful)
  static Future<Map<String, dynamic>> generateCardsForConcepts({
    required List<int> conceptIds,
    required List<String> languages,
  }) async {
    if (conceptIds.isEmpty) {
      return {
        'success': false,
        'message': 'At least one concept ID is required',
      };
    }
    
    if (languages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }
    
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/lemmas/generate');
    
    try {
      final body = {
        'concept_ids': conceptIds,
        'languages': languages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        
        // Check if this is a job response (new async format)
        final jobIds = data['job_ids'] as List<dynamic>?;
        if (jobIds != null && jobIds.isNotEmpty) {
          // Return immediately with job IDs - don't block on polling
          // The caller can poll in the background if needed
          return {
            'success': true,
            'message': 'Lemma generation queued',
            'data': {
              'job_ids': jobIds.cast<String>(),
              'total_jobs': jobIds.length,
            },
          };
        }
        
        // Fallback: if no job_ids, assume it's the old synchronous response
        // Check if there are any errors in the response
        final errors = data['errors'] as List<dynamic>?;
        if (errors != null && errors.isNotEmpty) {
          // If there are errors, treat as failure
          final errorMessages = errors.map((e) => e.toString()).join('\n');
          return {
            'success': false,
            'message': errorMessages,
            'data': data,
          };
        }
        
        return {
          'success': true,
          'message': 'Lemmas generated successfully',
          'data': data,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to generate cards',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Poll for batch job completion status
  static Future<Map<String, dynamic>> _pollForBatchJobCompletion(List<String> jobIds, {int maxAttempts = 240, Duration pollInterval = const Duration(milliseconds: 500)}) async {
    final batchStatusUrl = Uri.parse('${ApiConfig.apiBaseUrl}/lemmas/batch-status');
    
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await Future.delayed(pollInterval);
        
        final headers = await ApiConfig.getAuthHeaders();
        final response = await http.post(
          batchStatusUrl,
          headers: headers,
          body: jsonEncode({'job_ids': jobIds}),
        );
        
        if (response.statusCode == 200) {
          final statusData = jsonDecode(response.body) as Map<String, dynamic>;
          final jobs = statusData['jobs'] as List<dynamic>? ?? [];
          
          // Count completed and failed jobs
          int completed = 0;
          int failed = 0;
          List<String> errors = [];
          
          for (final job in jobs) {
            final jobMap = job as Map<String, dynamic>;
            final status = jobMap['status'] as String?;
            
            if (status == 'completed') {
              completed++;
            } else if (status == 'failed') {
              failed++;
              final error = jobMap['error'] as String?;
              if (error != null) {
                errors.add(error);
              }
            }
          }
          
          // If all jobs are done (completed or failed)
          if (completed + failed == jobIds.length) {
            if (failed == 0) {
              // All succeeded
              return {
                'success': true,
                'message': 'Lemmas generated successfully',
                'data': {
                  'lemmas_created': completed,
                  'total_jobs': jobIds.length,
                },
              };
            } else {
              // Some failed
              return {
                'success': failed < jobIds.length, // Partial success if some succeeded
                'message': 'Some lemmas failed to generate: ${errors.join('; ')}',
                'data': {
                  'lemmas_created': completed,
                  'failed': failed,
                  'total_jobs': jobIds.length,
                  'errors': errors,
                },
              };
            }
          }
          // If not all done, continue polling
        }
      } catch (e) {
        // On error, continue polling (might be temporary network issue)
        print('Error polling batch job status: $e');
      }
    }
    
    // Timeout
    return {
      'success': false,
      'message': 'Job completion timeout. Some generations may still be in progress.',
    };
  }

  /// Poll for job completion status
  static Future<Map<String, dynamic>> _pollForJobCompletion(String jobId, {int maxAttempts = 120, Duration pollInterval = const Duration(milliseconds: 500)}) async {
    final statusUrl = Uri.parse('${ApiConfig.apiBaseUrl}/lemma/status/$jobId');
    
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await Future.delayed(pollInterval);
        
        final response = await http.get(statusUrl);
        
        if (response.statusCode == 200) {
          final statusData = jsonDecode(response.body) as Map<String, dynamic>;
          final jobStatus = statusData['status'] as String?;
          
          if (jobStatus == 'completed') {
            final result = statusData['result'] as Map<String, dynamic>?;
            if (result != null) {
              return {
                'success': true,
                'message': 'Lemma generated successfully',
                'data': result,
              };
            }
          } else if (jobStatus == 'failed') {
            final error = statusData['error'] as String? ?? 'Unknown error';
            return {
              'success': false,
              'message': error,
            };
          }
          // If status is 'pending' or 'processing', continue polling
        } else if (response.statusCode == 404) {
          return {
            'success': false,
            'message': 'Job not found',
          };
        }
      } catch (e) {
        // On error, continue polling (might be temporary network issue)
        print('Error polling job status: $e');
      }
    }
    
    // Timeout
    return {
      'success': false,
      'message': 'Job completion timeout. The generation may still be in progress.',
    };
  }
}

