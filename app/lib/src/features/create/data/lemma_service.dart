import 'dart:async';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/create/data/network_utils.dart';

class LemmaService {
  /// Generate IPA pronunciation from a phrase already written in target language.
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful, contains 'ipa')
  static Future<Map<String, dynamic>> generateIpaFromPhrase({
    required String phrase,
    required String targetLanguage,
  }) async {
    final trimmedPhrase = phrase.trim();
    if (trimmedPhrase.isEmpty) {
      return {
        'success': false,
        'message': 'Phrase cannot be empty',
      };
    }
    try {
      final data = await ApiClient().post(
        '/lemma/generate-ipa',
        body: {
          'phrase': trimmedPhrase,
          'target_language': targetLanguage.toLowerCase(),
        },
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'message': 'IPA generated successfully',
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

  /// Generate grammar-focused description from a phrase already written in target language.
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': Map<String, dynamic> (if successful, contains 'description')
  static Future<Map<String, dynamic>> generateDescriptionFromPhrase({
    required String phrase,
    required String targetLanguage,
  }) async {
    final trimmedPhrase = phrase.trim();
    if (trimmedPhrase.isEmpty) {
      return {
        'success': false,
        'message': 'Phrase cannot be empty',
      };
    }
    try {
      final data = await ApiClient().post(
        '/lemma/generate-description',
        body: {
          'phrase': trimmedPhrase,
          'target_language': targetLanguage.toLowerCase(),
        },
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'message': 'Description generated successfully',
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
    String? attribution,
    int? conceptId,
  }) async {
    try {
      final body = <String, dynamic>{
        'term': term.trim(),
        'target_language': targetLanguage.toLowerCase(),
      };
      
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
      }
      if (attribution != null && attribution.trim().isNotEmpty) {
        body['attribution'] = attribution.trim();
      }
      if (conceptId != null) {
        body['concept_id'] = conceptId;
      }
      
      final data = await ApiClient().post('/lemma/generate', body: body) as Map<String, dynamic>;
      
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
    String? attribution,
    int? conceptId,
    String? authToken,
    bool notifyCardReady = true,
  }) async {
    if (targetLanguages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }
    
    try {
      final body = <String, dynamic>{
        'term': term.trim(),
        'target_languages': targetLanguages.map((lang) => lang.toLowerCase()).toList(),
      };
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
      }
      if (attribution != null && attribution.trim().isNotEmpty) {
        body['attribution'] = attribution.trim();
      }
      if (conceptId != null) {
        body['concept_id'] = conceptId;
      }
      if (!notifyCardReady) {
        body['notify_card_ready'] = false;
      }

      final data = await ApiClient().post(
        '/lemma/generate-batch',
        body: body,
        authTokenOverride: authToken,
      ) as Map<String, dynamic>;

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
    String? authToken,
    bool notifyCardReady = true,
  }) async {
    if (languages.isEmpty) {
      return {
        'success': false,
        'message': 'At least one language is required',
      };
    }

    Map<String, dynamic>? conceptData;
    try {
      conceptData = await ApiClient().get(
        '/concepts/$conceptId',
        authTokenOverride: authToken,
      ) as Map<String, dynamic>;
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': 'Failed to fetch concept data: ${e.message}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to fetch concept: ${e.toString()}',
      };
    }
    
    final term = conceptData['term'] as String?;
    final description = conceptData['description'] as String?;
    final attribution = conceptData['attribution'] as String?;
    
    if (term == null || term.isEmpty) {
      return {
        'success': false,
        'message': 'Concept term is missing',
      };
    }
    
    return await generateLemmasBatch(
      term: term,
      targetLanguages: languages,
      description: description,
      attribution: attribution,
      conceptId: conceptId,
      authToken: authToken,
      notifyCardReady: notifyCardReady,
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
    
    try {
      final body = {
        'concept_ids': conceptIds,
        'languages': languages.map((lang) => lang.toLowerCase()).toList(),
      };
      
      final data = await ApiClient().post('/lemmas/generate', body: body) as Map<String, dynamic>;
      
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

  /// Poll for batch job completion status
  static Future<Map<String, dynamic>> _pollForBatchJobCompletion(List<String> jobIds, {int maxAttempts = 240, Duration pollInterval = const Duration(milliseconds: 500)}) async {
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await Future.delayed(pollInterval);
        
        final statusData = await ApiClient().post(
          '/lemmas/status-batch',
          body: {'job_ids': jobIds},
        ) as Map<String, dynamic>;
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
      } on ApiException {
        // On API error, continue polling (might be temporary network issue)
        // Don't return error immediately, let it retry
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
    
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await Future.delayed(pollInterval);
        
        try {
          final statusData = await ApiClient().get('/lemma/status/$jobId') as Map<String, dynamic>;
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
            // Completed but no result - treat as failure so UI shows error
            return {
              'success': false,
              'message': 'Generation completed but no result was returned.',
            };
          } else if (jobStatus == 'failed') {
            final error = statusData['error'] as String? ?? 'Unknown error';
            return {
              'success': false,
              'message': error,
            };
          }
          // If status is 'pending' or 'processing', continue polling
        } on NotFoundException {
          return {
            'success': false,
            'message': 'Job not found',
          };
        } on ApiException {
          // On API error, continue polling (might be temporary network issue)
          // Don't return error immediately, let it retry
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

