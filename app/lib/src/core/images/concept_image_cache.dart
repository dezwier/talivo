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
      'concept_image_cache_v2',
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: 300,
    ),
  );
  static final Map<int, int> _conceptRevisions = <int, int>{};
  static final Map<String, Uint8List> _memoryBytesByUrl = <String, Uint8List>{};
  static final Map<int, Uint8List> _memoryBytesByConceptId = <int, Uint8List>{};

  static void _rememberBytes(String normalizedUrl, Uint8List bytes) {
    _memoryBytesByUrl[normalizedUrl] = bytes;
    final conceptId = _extractConceptIdFromUrl(normalizedUrl);
    if (conceptId != null) {
      _memoryBytesByConceptId[conceptId] = bytes;
    }
  }

  static int _revisionForConcept(int conceptId) => _conceptRevisions[conceptId] ?? 0;

  static int? _extractConceptIdFromUrl(String url) {
    final match = RegExp(r'/assets/(\d+)\.jpg(?:\?|$)').firstMatch(url);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Prefer a URL from the API (CDN or relative /assets). Fallback for uploads
  /// that only return the file bytes.
  static String conceptImageUrl(int conceptId, {String? preferred}) {
    final trimmed = preferred?.trim() ?? '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/assets/')) {
      return trimmed;
    }
    return '/assets/$conceptId.jpg';
  }

  /// Fully resolved URL as used for HTTP (no in-memory `v=` cache buster).
  static String? _resolveFullUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return null;
    if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
      return rawUrl;
    }
    return '${ApiConfig.baseUrl}${rawUrl.startsWith('/') ? rawUrl : '/$rawUrl'}';
  }

  static String? normalizeUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return null;
    final resolvedUrl = _resolveFullUrl(rawUrl);
    if (resolvedUrl == null) return null;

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
    final memoryHit = _memoryBytesByUrl[normalizedUrl];
    if (memoryHit != null) return memoryHit;

    try {
      final headers = await _buildHeaders();
      final file = await _cacheManager.getSingleFile(
        normalizedUrl,
        headers: headers,
      );
      final bytes = await file.readAsBytes();
      _rememberBytes(normalizedUrl, bytes);
      final conceptId = _extractConceptIdFromUrl(normalizedUrl);
      if (conceptId != null) {
        final baseKey = _resolveFullUrl('/assets/$conceptId.jpg');
        if (baseKey != null && baseKey != normalizedUrl) {
          _memoryBytesByUrl[baseKey] = bytes;
        }
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Uint8List? getMemoryImageBytes(String? rawUrl) {
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return null;
    return _memoryBytesByUrl[normalizedUrl];
  }

  /// Memory hit by concept id (covers bare `/assets/{id}.jpg` and `?v=` keys).
  static Uint8List? getMemoryImageBytesForConcept(int conceptId) {
    if (conceptId <= 0) return null;
    final byId = _memoryBytesByConceptId[conceptId];
    if (byId != null) return byId;
    final baseKey = _resolveFullUrl('/assets/$conceptId.jpg');
    if (baseKey == null) return null;
    final direct = _memoryBytesByUrl[baseKey];
    if (direct != null) return direct;
    final withRevision = normalizeUrl('/assets/$conceptId.jpg');
    if (withRevision != null && withRevision != baseKey) {
      return _memoryBytesByUrl[withRevision];
    }
    return null;
  }

  /// Preload picker bytes for a concept before the server image is available.
  static void warmLocalImageForConcept(int conceptId, Uint8List bytes) {
    if (conceptId <= 0) return;
    _memoryBytesByConceptId[conceptId] = bytes;
    final baseKey = _resolveFullUrl('/assets/$conceptId.jpg');
    if (baseKey == null) return;
    _memoryBytesByUrl[baseKey] = bytes;
  }

  static Future<void> _removeFileQuiet(String url) async {
    try {
      await _cacheManager.removeFile(url);
    } catch (_) {}
  }

  static Future<void> evict(String? rawUrl) async {
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return;
    _memoryBytesByUrl.remove(normalizedUrl);
    final resolved = _resolveFullUrl(rawUrl);
    final conceptId = resolved != null ? _extractConceptIdFromUrl(resolved) : null;
    // Disk cache is keyed by exact URL. After restart, revision is 0 and fetches use the
    // bare asset URL — that entry must be removed too, not only `?v=` variants.
    if (conceptId != null) {
      final baseKey = _resolveFullUrl('/assets/$conceptId.jpg');
      if (baseKey != null && baseKey != normalizedUrl) {
        _memoryBytesByUrl.remove(baseKey);
        await _removeFileQuiet(baseKey);
      }
    }
    await _removeFileQuiet(normalizedUrl);
  }

  static Future<void> evictConcept(int conceptId) async {
    final baseKey = _resolveFullUrl('/assets/$conceptId.jpg');
    if (baseKey == null) return;

    final prevRevision = _revisionForConcept(conceptId);
    _conceptRevisions[conceptId] = prevRevision + 1;
    _memoryBytesByConceptId.remove(conceptId);
    _memoryBytesByUrl.remove(baseKey);

    await _removeFileQuiet(baseKey);
    if (prevRevision > 0) {
      final sep = baseKey.contains('?') ? '&' : '?';
      final prevUrl = '$baseKey${sep}v=$prevRevision';
      _memoryBytesByUrl.remove(prevUrl);
      await _removeFileQuiet(prevUrl);
    }
  }

  static Future<Uint8List?> refresh(String? rawUrl) async {
    await evict(rawUrl);
    return getImageBytes(rawUrl);
  }
}
