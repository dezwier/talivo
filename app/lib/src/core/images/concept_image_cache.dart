import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Shared cache manager for concept images.
///
/// Keeps disk+memory cache for normal viewing and supports explicit invalidation
/// after image mutations (upload/generation) to avoid stale renders.
class ConceptImageCache {
  static final CacheManager _cacheManager = CacheManager(
    Config(
      'concept_image_cache_v1',
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: 300,
    ),
  );
  static final Map<int, int> _conceptRevisions = <int, int>{};

  static int _revisionForConcept(int conceptId) => _conceptRevisions[conceptId] ?? 0;

  static int? _extractConceptIdFromUrl(String url) {
    final match = RegExp(r'/assets/(\d+)\.jpg(?:\?|$)').firstMatch(url);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  static String? normalizeUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return null;
    final resolvedUrl = rawUrl.startsWith('http://') || rawUrl.startsWith('https://')
        ? rawUrl
        : '${ApiConfig.baseUrl}${rawUrl.startsWith('/') ? rawUrl : '/$rawUrl'}';

    final conceptId = _extractConceptIdFromUrl(resolvedUrl);
    if (conceptId == null) return resolvedUrl;
    final revision = _revisionForConcept(conceptId);
    if (revision <= 0) return resolvedUrl;

    final separator = resolvedUrl.contains('?') ? '&' : '?';
    return '$resolvedUrl${separator}v=$revision';
  }

  static Future<Map<String, String>> _buildHeaders() async {
    final headers = Map<String, String>.from(ApiConfig.getDefaultHeaders());
    final token = await TokenStorage.getToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<Uint8List?> getImageBytes(String? rawUrl) async {
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return null;

    try {
      final headers = await _buildHeaders();
      final file = await _cacheManager.getSingleFile(
        normalizedUrl,
        headers: headers,
      );
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static Future<void> evict(String? rawUrl) async {
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return;
    await _cacheManager.removeFile(normalizedUrl);
  }

  static Future<void> evictConcept(int conceptId) async {
    _conceptRevisions[conceptId] = _revisionForConcept(conceptId) + 1;
    await evict('/assets/$conceptId.jpg');
  }

  static Future<Uint8List?> refresh(String? rawUrl) async {
    await evict(rawUrl);
    return getImageBytes(rawUrl);
  }
}
