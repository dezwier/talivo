import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Long TTL for language-feature breakdown cache (data rarely goes stale).
const Duration _grammarBreakdownCacheTtl = Duration(days: 30);

/// Service for fetching language-feature breakdown of lemmas (word groups + explanations).
class GrammarBreakdownService {
  /// Stands in for the API's GETs in tests.
  @visibleForTesting
  static Future<dynamic> Function(String path, Map<String, String> query)? debugGet;

  static Future<dynamic> _get(String path, Map<String, String> query) =>
      debugGet?.call(path, query) ?? ApiClient().get(path, queryParameters: query);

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

  /// The breakdown of [lemmaId] the server has, with explanations in
  /// [explanationLanguageCode] (e.g. the user's native language; null: the server uses the
  /// profile's); empty when there is none yet. The app never has one made: the nightly job does
  /// (api `crons.yaml`, vocab_breakdown).
  ///
  /// It goes with the lemma text the user sees, which changes when a new model's version is
  /// shown, so the server decides and the device cache is only the fallback when the server
  /// cannot be reached. Throws [ApiException] when neither has an answer.
  static Future<GrammarBreakdownResult> getBreakdown({
    required int lemmaId,
    String? explanationLanguageCode,
    required int userId,
  }) async {
    final cache = ApiResponseCache.instance;
    final cacheName = _cacheKey(lemmaId, explanationLanguageCode);
    final language = (explanationLanguageCode ?? '').trim().toLowerCase();
    try {
      final data = await _get(
        '/grammar-breakdown/$lemmaId',
        {
          'only_from_db': 'true',
          if (language.isNotEmpty) 'explanation_language': language,
        },
      ) as Map<String, dynamic>?;
      if (data == null) return const GrammarBreakdownResult(breakdown: []);
      final result = GrammarBreakdownResult.fromJson(data);
      await cache.set(cacheName, userId, result.toJson());
      return result;
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        await cache.removeGrammarBreakdownForLemma(lemmaId);
        return const GrammarBreakdownResult(breakdown: []);
      }
      final cached = await cache.get(cacheName, userId, ttl: _grammarBreakdownCacheTtl);
      final map = cached == null ? null : _decode(cached);
      if (map != null) return GrammarBreakdownResult.fromJson(map);
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load language feature breakdown: $e');
    }
  }

  /// Whether the server has a breakdown for this lemma and language.
  static Future<bool> exists({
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
      final data = await _get(path, queryParams) as Map<String, dynamic>?;
      return data?['exists'] as bool? ?? false;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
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
