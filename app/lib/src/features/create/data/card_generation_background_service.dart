import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';

/// Service to manage background lemma generation tasks.
/// Persists state to SharedPreferences so it can survive app backgrounding.
/// All state is scoped by [userId] so each user's generation is isolated.
class CardGenerationBackgroundService {
  static const String _keyPrefix = 'card_generation_';

  /// Prevents duplicate executeTask loops for the same user (e.g. resume after login while original run still active).
  static final Set<int> _runningUserIds = <int>{};

  static String _key(int userId, String suffix) => '${_keyPrefix}${userId}_$suffix';

  /// Start a background lemma generation task
  static Future<void> startTask({
    required int userId,
    required List<int> conceptIds,
    required Map<int, String> conceptTerms,
    required Map<int, List<String>> conceptMissingLanguages,
    required List<String> selectedLanguages,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // Save initial state (user-scoped keys)
    await prefs.setBool(_key(userId, 'is_running'), true);
    await prefs.setInt(_key(userId, 'total_concepts'), conceptIds.length);
    await prefs.setInt(_key(userId, 'current_index'), 0);
    await prefs.setInt(_key(userId, 'concepts_processed'), 0);
    await prefs.setInt(_key(userId, 'cards_created'), 0);
    await prefs.setDouble(_key(userId, 'session_cost'), 0.0);
    await prefs.setStringList(_key(userId, 'errors'), []);
    await prefs.setStringList(_key(userId, 'selected_languages'), selectedLanguages);
    await prefs.setStringList(_key(userId, 'concept_ids'), conceptIds.map((id) => id.toString()).toList());
    await prefs.setString(_key(userId, 'concept_terms'), jsonEncode(conceptTerms.map((k, v) => MapEntry(k.toString(), v.toString()))));
    await prefs.setString(_key(userId, 'concept_missing_languages'), jsonEncode(conceptMissingLanguages.map((k, v) => MapEntry(k.toString(), v))));
    await prefs.setBool(_key(userId, 'is_cancelled'), false);
  }

  /// Get current task state for [userId]. Returns null if [userId] is null or no state exists.
  /// Returns state even when task has stopped (isRunning false) so client can read final conceptsProcessed etc.
  static Future<Map<String, dynamic>?> getTaskState(int? userId) async {
    if (userId == null) return null;
    final prefs = await SharedPreferences.getInstance();
    final isRunning = prefs.getBool(_key(userId, 'is_running')) ?? false;
    final hasTaskData = prefs.getInt(_key(userId, 'total_concepts')) != null ||
        (prefs.getStringList(_key(userId, 'concept_ids')) ?? []).isNotEmpty;
    if (!hasTaskData) {
      return null;
    }

    final conceptIdsStr = prefs.getStringList(_key(userId, 'concept_ids')) ?? [];
    final conceptIds = conceptIdsStr.map((id) => int.parse(id)).toList();

    final conceptTermsStr = prefs.getString(_key(userId, 'concept_terms')) ?? '{}';
    final conceptTermsMap = jsonDecode(conceptTermsStr) as Map<String, dynamic>;
    final conceptTerms = conceptTermsMap.map((k, v) {
      if (v is Map) {
        final termValue = v['term'] as String?;
        if (termValue != null) {
          return MapEntry(int.parse(k), termValue);
        }
      }
      return MapEntry(int.parse(k), v.toString());
    });

    final conceptMissingLanguagesStr = prefs.getString(_key(userId, 'concept_missing_languages')) ?? '{}';
    final conceptMissingLanguagesMap = jsonDecode(conceptMissingLanguagesStr) as Map<String, dynamic>? ?? {};
    final conceptMissingLanguages = <int, List<String>>{};
    for (final entry in conceptMissingLanguagesMap.entries) {
      final key = int.tryParse(entry.key.toString()) ?? -1;
      if (key < 0) continue;
      final v = entry.value;
      if (v is List) {
        conceptMissingLanguages[key] = v.map((e) => e.toString()).toList();
      } else if (v != null) {
        conceptMissingLanguages[key] = [v.toString()];
      }
    }

    return {
      'isRunning': isRunning,
      'totalConcepts': prefs.getInt(_key(userId, 'total_concepts')),
      'currentIndex': prefs.getInt(_key(userId, 'current_index')) ?? 0,
      'currentTerm': prefs.getString(_key(userId, 'current_term')),
      'conceptsProcessed': prefs.getInt(_key(userId, 'concepts_processed')) ?? 0,
      'cardsCreated': prefs.getInt(_key(userId, 'cards_created')) ?? 0,
      'sessionCostUsd': prefs.getDouble(_key(userId, 'session_cost')) ?? 0.0,
      'errors': prefs.getStringList(_key(userId, 'errors')) ?? [],
      'selectedLanguages': prefs.getStringList(_key(userId, 'selected_languages')) ?? [],
      'conceptIds': conceptIds,
      'conceptTerms': conceptTerms,
      'conceptMissingLanguages': conceptMissingLanguages,
      'isCancelled': prefs.getBool(_key(userId, 'is_cancelled')) ?? false,
    };
  }

  /// Update progress during task execution
  static Future<void> updateProgress({
    required int userId,
    required int currentIndex,
    String? currentTerm,
    required int conceptsProcessed,
    required int cardsCreated,
    required double sessionCostUsd,
    List<String>? errors,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(userId, 'current_index'), currentIndex);
    if (currentTerm != null) {
      await prefs.setString(_key(userId, 'current_term'), currentTerm);
    }
    await prefs.setInt(_key(userId, 'concepts_processed'), conceptsProcessed);
    await prefs.setInt(_key(userId, 'cards_created'), cardsCreated);
    await prefs.setDouble(_key(userId, 'session_cost'), sessionCostUsd);
    if (errors != null) {
      await prefs.setStringList(_key(userId, 'errors'), errors);
    }
  }

  /// Mark task as cancelled
  static Future<void> cancelTask({required int userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId, 'is_cancelled'), true);
  }

  /// Check if task is cancelled
  static Future<bool> isCancelled({required int userId}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(userId, 'is_cancelled')) ?? false;
  }

  /// Mark task as complete but keep progress keys so the client can read final counts (e.g. when cancelled).
  /// Progress keys are overwritten on next startTask().
  static Future<void> completeTask({required int userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId, 'is_running'), false);
  }

  /// Execute the lemma generation task.
  /// [taskAuthToken] if set, use this token for API calls so the job continues after the user logs out.
  /// [initialState] optional: when provided (e.g. right after startTask), use this for
  /// conceptIds, conceptTerms, conceptMissingLanguages, selectedLanguages so we don't
  /// rely on reading them back from SharedPreferences (avoids decode/race issues).
  /// Only one executeTask loop runs per userId at a time; duplicate calls (e.g. resume after login) return immediately.
  static Future<Map<String, dynamic>> executeTask({
    required int userId,
    String? taskAuthToken,
    Map<String, dynamic>? initialState,
  }) async {
    if (_runningUserIds.contains(userId)) {
      return {'success': true, 'message': 'Task already running for user'};
    }
    _runningUserIds.add(userId);
    try {
      final prefsState = await getTaskState(userId);
      if (prefsState == null) {
        return {
          'success': false,
          'message': 'No task state found',
        };
      }
      final state = initialState != null
          ? <String, dynamic>{...prefsState, ...initialState}
          : prefsState;

      final taskCancelled = await isCancelled(userId: userId);
      if (taskCancelled) {
        await completeTask(userId: userId);
        return {
          'success': false,
          'message': 'Task was cancelled',
        };
      }

      final conceptIds = state['conceptIds'] as List<int>;
    final conceptTerms = state['conceptTerms'] as Map<int, String>;
    final conceptMissingLanguages = state['conceptMissingLanguages'] as Map<int, List<String>>;
    final selectedLanguages = List<String>.from(state['selectedLanguages'] as List? ?? []);
    final currentIndex = state['currentIndex'] as int;
    int conceptsProcessed = state['conceptsProcessed'] as int;
    int cardsCreated = state['cardsCreated'] as int;
    double sessionCostUsd = state['sessionCostUsd'] as double;
    List<String> errors = List<String>.from(state['errors'] as List);

    // Throttle to stay under API rate limit (120 requests per 60s for /lemma/generate-batch)
    const throttleDelay = Duration(milliseconds: 700); // ~85/min, safe margin under 120/min

    // Process remaining concepts
    for (int i = currentIndex; i < conceptIds.length; i++) {
      // Check if cancelled
      final cancelled = await isCancelled(userId: userId);
      if (cancelled) {
        break;
      }

      // Delay before every request to avoid rate limit (including first, to avoid burst after resume)
      await Future.delayed(throttleDelay);

      final conceptId = conceptIds[i];
      final conceptTerm = conceptTerms[conceptId] ?? 'Unknown';

      // Update current progress
      await updateProgress(
        userId: userId,
        currentIndex: i,
        currentTerm: conceptTerm,
        conceptsProcessed: conceptsProcessed,
        cardsCreated: cardsCreated,
        sessionCostUsd: sessionCostUsd,
        errors: errors,
      );

      // Get missing languages for this concept (only generate for languages that are actually missing)
      List<String> missingLanguagesForConcept = conceptMissingLanguages[conceptId] ?? [];
      if (missingLanguagesForConcept.isEmpty && selectedLanguages.isNotEmpty) {
        missingLanguagesForConcept = selectedLanguages;
      }
      if (missingLanguagesForConcept.isEmpty) {
        conceptsProcessed++;
        continue;
      }

      // Generate cards for this concept (only for missing languages)
      // Use taskAuthToken so job continues after user logs out or another user logs in
      final generateResult = await FlashcardService.generateCardsForConcept(
        conceptId: conceptId,
        languages: missingLanguagesForConcept,
        authToken: taskAuthToken,
        notifyCardReady: false,
      );

      if (generateResult['success'] == true) {
        final data = generateResult['data'] as Map<String, dynamic>?;
        // Count only the lemmas created for missing languages (which should be all of them)
        // The API returns all lemmas, but we only requested missing languages, so count those
        final cardsCreatedForConcept = missingLanguagesForConcept.length;
        final costUsd = (data?['session_cost_usd'] as num?)?.toDouble() ?? 0.0;

        conceptsProcessed++;
        cardsCreated += cardsCreatedForConcept;
        sessionCostUsd += costUsd;
        if (kDebugMode) {
          debugPrint('[CardGeneration] Concept $conceptId ($conceptTerm): ${cardsCreatedForConcept} lemmas, \$${costUsd.toStringAsFixed(4)}');
        }
      } else {
        final errorMsg = generateResult['message'] as String? ?? 'Unknown error';
        errors.add('Concept $conceptId ($conceptTerm): $errorMsg');
        if (kDebugMode) {
          debugPrint('[CardGeneration] Concept $conceptId failed: $errorMsg');
        }
      }

      // Update progress after each concept
      await updateProgress(
        userId: userId,
        currentIndex: i + 1,
        currentTerm: null,
        conceptsProcessed: conceptsProcessed,
        cardsCreated: cardsCreated,
        sessionCostUsd: sessionCostUsd,
        errors: errors,
      );
    }

      // Complete the task
      await completeTask(userId: userId);

      return {
        'success': true,
        'message': 'Task completed',
        'data': {
          'conceptsProcessed': conceptsProcessed,
          'cardsCreated': cardsCreated,
          'sessionCostUsd': sessionCostUsd,
          'errors': errors,
        },
      };
    } finally {
      _runningUserIds.remove(userId);
    }
  }
}

