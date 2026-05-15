import 'dart:convert';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Long TTL for language-feature breakdown cache (data rarely goes stale).
const Duration _grammarBreakdownCacheTtl = Duration(days: 30);

/// One bullet: for phrases/sentences, [wordGroup] is a lemma-language chunk; for word lemmas,
/// [wordGroup] holds the native-language feature label (API key `feature`).
class GrammarBreakdownItem {
  const GrammarBreakdownItem({
    required this.wordGroup,
    required this.explanation,
  });

  /// Left column: lemma-language chunk, or native-language feature title for word entries.
  final String wordGroup;
  final String explanation;

  factory GrammarBreakdownItem.fromJson(Map<String, dynamic> json) {
    final feature = (json['feature'] as String? ?? '').trim();
    final wg = (json['word_group'] as String? ?? '').trim();
    return GrammarBreakdownItem(
      wordGroup: feature.isNotEmpty ? feature : wg,
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (wordGroup.isNotEmpty) 'word_group': wordGroup,
        'explanation': explanation,
      };
}

/// Result of a language-feature breakdown request (breakdown list + optional native translation).
class GrammarBreakdownResult {
  const GrammarBreakdownResult({
    required this.breakdown,
    this.nativeTranslation,
    this.phraseLanguageCode,
  });

  final List<GrammarBreakdownItem> breakdown;
  final String? nativeTranslation;
  final String? phraseLanguageCode;

  factory GrammarBreakdownResult.fromJson(Map<String, dynamic> json) {
    final breakdown = json['breakdown'] as List<dynamic>?;
    final items = breakdown != null
        ? breakdown
            .map((e) => GrammarBreakdownItem.fromJson(e as Map<String, dynamic>))
            .toList()
        : <GrammarBreakdownItem>[];
    final nativeTranslation = json['native_translation'] as String?;
    final phraseLanguageCode = json['phrase_language_code'] as String?;
    return GrammarBreakdownResult(
      breakdown: items,
      nativeTranslation: nativeTranslation?.trim().isEmpty == true
          ? null
          : nativeTranslation?.trim(),
      phraseLanguageCode: phraseLanguageCode?.trim().isEmpty == true
          ? null
          : phraseLanguageCode?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'breakdown': breakdown.map((e) => e.toJson()).toList(),
        if (nativeTranslation != null) 'native_translation': nativeTranslation,
        if (phraseLanguageCode != null) 'phrase_language_code': phraseLanguageCode,
      };
}

/// Service for fetching language-feature breakdown of lemmas (word groups + explanations).
class GrammarBreakdownService {
  static String _cacheKey(int lemmaId, String? explanationLanguageCode) {
    final lang = (explanationLanguageCode ?? '').trim().toLowerCase();
    return 'gb_${lemmaId}_${lang.isEmpty ? "default" : lang}';
  }

  static Future<GrammarBreakdownResult> _getFromApi(
    int lemmaId,
    String? explanationLanguageCode, {
    bool onlyFromDb = false,
    bool refresh = false,
  }) async {
    final queryParams = <String, String>{};
    if (explanationLanguageCode != null &&
        explanationLanguageCode.trim().isNotEmpty) {
      queryParams['explanation_language'] =
          explanationLanguageCode.trim().toLowerCase();
    }
    if (onlyFromDb) queryParams['only_from_db'] = 'true';
    if (refresh) queryParams['refresh'] = 'true';
    final path = '/grammar-breakdown/$lemmaId';
    final data = await ApiClient().get(
      path,
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    ) as Map<String, dynamic>?;
    if (data == null) return const GrammarBreakdownResult(breakdown: []);
    return GrammarBreakdownResult.fromJson(data);
  }

  /// Fetches language-feature breakdown for [lemmaId].
  /// Uses [explanationLanguageCode] (e.g. user's native); if null, backend uses user's profile language.
  /// When [userId] is set and [forceRefresh] is false: tries client cache, then DB-only API, then (if [generateIfMissing]) generate API; fills cache on success.
  /// When [generateIfMissing] is false, returns an empty breakdown if nothing is cached (no quota, no Gemini).
  /// When [forceRefresh] is true (e.g. slidable): skips cache and DB-only; calls API with refresh to fill DB and cache.
  ///
  /// Returns [GrammarBreakdownResult] or throws [ApiException].
  static Future<GrammarBreakdownResult> getBreakdown({
    required int lemmaId,
    String? explanationLanguageCode,
    int? userId,
    bool forceRefresh = false,
    bool generateIfMissing = true,
  }) async {
    try {
      if (userId != null && !forceRefresh) {
        // 1. Try client cache
        final cacheName = _cacheKey(lemmaId, explanationLanguageCode);
        final cached = await ApiResponseCache.instance.get(
          cacheName,
          userId,
          ttl: _grammarBreakdownCacheTtl,
        );
        if (cached != null) {
          try {
            final map = jsonDecode(cached) as Map<String, dynamic>?;
            if (map != null) {
              return GrammarBreakdownResult.fromJson(map);
            }
          } catch (_) {
            // Fall through to API
          }
        }

        // 2. Try DB-only (no quota)
        try {
          final result = await _getFromApi(
            lemmaId,
            explanationLanguageCode,
            onlyFromDb: true,
          );
          await ApiResponseCache.instance.set(
            cacheName,
            userId,
            result.toJson(),
          );
          return result;
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
          if (!generateIfMissing) {
            return const GrammarBreakdownResult(breakdown: []);
          }
        }

        if (!generateIfMissing) {
          return const GrammarBreakdownResult(breakdown: []);
        }

        // 3. Generate (quota applies)
        final result = await _getFromApi(lemmaId, explanationLanguageCode);
        await ApiResponseCache.instance.set(
          cacheName,
          userId,
          result.toJson(),
        );
        return result;
      }

      // forceRefresh (e.g. slidable): call API with refresh, fill cache on success
      final result = await _getFromApi(
        lemmaId,
        explanationLanguageCode,
        refresh: forceRefresh,
      );
      if (userId != null) {
        await ApiResponseCache.instance.set(
          _cacheKey(lemmaId, explanationLanguageCode),
          userId,
          result.toJson(),
        );
      }
      return result;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load language feature breakdown: $e');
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

  /// Get daily language-feature breakdown quota (same shape as ConceptService.getDailyQuota).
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

  /// Invalidate cached language-feature breakdown rows for this lemma.
  /// When [explanationLanguageCode] is null, backend deletes all cached breakdown
  /// variants for the lemma.
  static Future<void> invalidateForLemma({
    required int lemmaId,
    String? explanationLanguageCode,
  }) async {
    final params = <String, String>{};
    final lang = explanationLanguageCode?.trim().toLowerCase();
    if (lang != null && lang.isNotEmpty) {
      params['explanation_language'] = lang;
    }
    final path = params.isEmpty
        ? '/grammar-breakdown/$lemmaId'
        : '/grammar-breakdown/$lemmaId?${Uri(queryParameters: params).query}';
    try {
      await ApiClient().delete(path);
    } on ApiException {
      // Best-effort invalidation.
    } catch (_) {
      // Best-effort invalidation.
    }
    await ApiResponseCache.instance.removeGrammarBreakdownForLemma(lemmaId);
  }
}
