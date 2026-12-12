import 'dart:convert';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Long TTL for language-feature breakdown cache (data rarely goes stale).
const Duration _grammarBreakdownCacheTtl = Duration(days: 30);

/// Service for fetching language-feature breakdown of lemmas (word groups + explanations).
class GrammarBreakdownService {
  static Map<String, dynamic>? _decode(String cached) {
    try {
      return jsonDecode(cached) as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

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
    // May generate on the server: one long try, not three.
    final data = await ApiClient().get(
      '/grammar-breakdown/$lemmaId',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
      retry: false,
      timeout: ApiClient.longTimeout,
    ) as Map<String, dynamic>?;
    if (data == null) return const GrammarBreakdownResult(breakdown: []);
    return GrammarBreakdownResult.fromJson(data);
  }

  /// Fetches language-feature breakdown for [lemmaId].
  /// Uses [explanationLanguageCode] (e.g. user's native); if null, backend uses user's profile language.
  /// When [userId] is set and [forceRefresh] is false: asks the DB-only API (the device cache only
  /// when that fails other than with 404), then (if [generateIfMissing]) the generate API; fills
  /// the cache on success. When [generateIfMissing] is false, a 404 returns an empty breakdown.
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
        // 1. The server's breakdown (DB only, no quota). It goes with the lemma text the user
        // sees, which changes when a new model's version is shown, so the server decides and
        // the device cache is only the fallback when the server cannot be reached.
        final cacheName = _cacheKey(lemmaId, explanationLanguageCode);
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
          if (e.statusCode == 404) {
            await ApiResponseCache.instance.removeGrammarBreakdownForLemma(lemmaId);
            if (!generateIfMissing) {
              return const GrammarBreakdownResult(breakdown: []);
            }
          } else {
            // 2. Offline or a server error: the last breakdown this device saw.
            final cached = await ApiResponseCache.instance.get(
              cacheName,
              userId,
              ttl: _grammarBreakdownCacheTtl,
            );
            final map = cached == null ? null : _decode(cached);
            if (map != null) return GrammarBreakdownResult.fromJson(map);
            rethrow;
          }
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
