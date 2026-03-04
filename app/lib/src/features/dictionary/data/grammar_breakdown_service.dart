import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/create/data/network_utils.dart';

/// One bullet: word group (in lemma language) + one-sentence explanation (in user language).
class GrammarBreakdownItem {
  const GrammarBreakdownItem({
    required this.wordGroup,
    required this.explanation,
  });

  final String wordGroup;
  final String explanation;

  factory GrammarBreakdownItem.fromJson(Map<String, dynamic> json) {
    return GrammarBreakdownItem(
      wordGroup: (json['word_group'] as String? ?? '').trim(),
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }
}

/// Result of a grammar breakdown request (breakdown list + optional native translation).
class GrammarBreakdownResult {
  const GrammarBreakdownResult({
    required this.breakdown,
    this.nativeTranslation,
    this.phraseLanguageCode,
  });

  final List<GrammarBreakdownItem> breakdown;
  final String? nativeTranslation;
  final String? phraseLanguageCode;
}

/// Service for fetching grammatical breakdown of lemmas (word groups + explanations).
class GrammarBreakdownService {
  /// Fetches grammatical breakdown for [lemmaId].
  /// Uses [explanationLanguageCode] (e.g. user's native); if null, backend uses user's profile language.
  ///
  /// Returns [GrammarBreakdownResult] or throws [ApiException].
  static Future<GrammarBreakdownResult> getBreakdown({
    required int lemmaId,
    String? explanationLanguageCode,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (explanationLanguageCode != null &&
          explanationLanguageCode.trim().isNotEmpty) {
        queryParams['explanation_language'] =
            explanationLanguageCode.trim().toLowerCase();
      }
      final path = '/grammar-breakdown/$lemmaId';
      final data = await ApiClient().get(
        path,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      ) as Map<String, dynamic>?;
      if (data == null) {
        return const GrammarBreakdownResult(breakdown: []);
      }
      final breakdown = data['breakdown'] as List<dynamic>?;
      if (breakdown == null) {
        return const GrammarBreakdownResult(breakdown: []);
      }
      final items = breakdown
          .map((e) => GrammarBreakdownItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final nativeTranslation = data['native_translation'] as String?;
      final phraseLanguageCode = data['phrase_language_code'] as String?;
      return GrammarBreakdownResult(
        breakdown: items,
        nativeTranslation: nativeTranslation?.trim().isEmpty == true
            ? null
            : nativeTranslation?.trim(),
        phraseLanguageCode: phraseLanguageCode?.trim().isEmpty == true
            ? null
            : phraseLanguageCode?.trim(),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load grammatical breakdown: $e');
    }
  }

  /// Returns whether a cached breakdown exists for this lemma + language (no quota consumed).
  /// Use to decide if the button should stay enabled when quota is exhausted.
  static Future<bool> getCachedExists({
    required int lemmaId,
    String? explanationLanguageCode,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (explanationLanguageCode != null &&
          explanationLanguageCode.trim().isNotEmpty) {
        queryParams['explanation_language'] =
            explanationLanguageCode.trim().toLowerCase();
      }
      final path = '/grammar-breakdown/$lemmaId/exists';
      final data = await ApiClient().get(
        path,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      ) as Map<String, dynamic>?;
      return data?['exists'] as bool? ?? false;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Get daily grammar breakdown quota (same shape as ConceptService.getDailyQuota).
  /// Returns success, data: used_today, limit, remaining_today, is_subscriber (optional).
  static Future<Map<String, dynamic>> getDailyQuota() async {
    try {
      final data = await ApiClient().get('/grammar-breakdown/daily-quota') as Map<String, dynamic>;
      final usedToday = data['used_today'] as int? ?? data['usedToday'] as int? ?? 0;
      final limit = data['limit'] as int? ?? 10;
      final remainingFromApi = data['remaining_today'] as int? ?? data['remainingToday'] as int?;
      final remainingToday = remainingFromApi ?? (limit - usedToday).clamp(0, 0x7FFFFFFF);
      final isSubscriber = data['is_subscriber'] as bool? ?? data['isSubscriber'] as bool? ?? false;
      return {
        'success': true,
        'data': {
          'used_today': usedToday,
          'limit': limit,
          'remaining_today': remainingToday,
          'is_subscriber': isSubscriber,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': NetworkUtils.formatNetworkError(e)};
    }
  }
}
