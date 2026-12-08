import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/app_session.dart';

/// Shared cache manager for concept images.
///
/// Keeps disk+memory cache for normal viewing and supports explicit invalidation
/// after image mutations (upload/generation) to avoid stale renders.
/// `/assets/<concept id>.webp` (and `.jpg`, stored before the WebP backfill).
final RegExp conceptImageUrlPattern =
    RegExp(r'/assets/(\d+)\.(?:webp|jpg)(?:\?|$)');

/// Path of a concept's image: `/assets/<id>.webp`.
String conceptImagePath(int conceptId) => '/assets/$conceptId.webp';

class ConceptImageCache {
  static const int maxMemoryEntries = 100;

  static final CacheManager _cacheManager = CacheManager(
    Config(
      // v3: eviction must cover CDN URLs (`media.talivo.org?...v=`), not only
      // the API host. Bump the store so leftover v2 entries cannot resurface.
      'concept_image_cache_v3',
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: 300,
    ),
  );
  static final Map<int, int> _conceptRevisions = <int, int>{};
  static final Map<int, Set<String>> _cachedUrlsByConceptId =
      <int, Set<String>>{};
  static final LinkedHashMap<String, Uint8List> _memoryBytesByUrl =
      LinkedHashMap<String, Uint8List>();
  static final LinkedHashMap<int, Uint8List> _memoryBytesByConceptId =
      LinkedHashMap<int, Uint8List>();

  static void _evictOverflow(Map<dynamic, Uint8List> map) {
    while (map.length > maxMemoryEntries) {
      map.remove(map.keys.first);
    }
  }

  static void _touchUrl(String key, Uint8List bytes) {
    _memoryBytesByUrl.remove(key);
    _memoryBytesByUrl[key] = bytes;
    _evictOverflow(_memoryBytesByUrl);
  }

  static void _touchConcept(int conceptId, Uint8List bytes) {
    _memoryBytesByConceptId.remove(conceptId);
    _memoryBytesByConceptId[conceptId] = bytes;
    _evictOverflow(_memoryBytesByConceptId);
  }

  static void _rememberBytes(String normalizedUrl, Uint8List bytes) {
    _touchUrl(normalizedUrl, bytes);
    final conceptId = _extractConceptIdFromUrl(normalizedUrl);
    if (conceptId != null) {
      _touchConcept(conceptId, bytes);
      (_cachedUrlsByConceptId[conceptId] ??= <String>{}).add(normalizedUrl);
    }
  }

  static String _stripQuery(String url) {
    final index = url.indexOf('?');
    return index < 0 ? url : url.substring(0, index);
  }

  static Uint8List? _memoryHitUrl(String key) {
    final bytes = _memoryBytesByUrl.remove(key);
    if (bytes == null) return null;
    _memoryBytesByUrl[key] = bytes;
    return bytes;
  }

  static int _revisionForConcept(int conceptId) =>
      _conceptRevisions[conceptId] ?? 0;

  static int? _extractConceptIdFromUrl(String url) {
    final match = conceptImageUrlPattern.firstMatch(url);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Prefer a URL from the API (CDN or relative /assets). Empty if unknown —
  /// do not invent a Railway `/assets/{id}.webp` path.
  static String conceptImageUrl(int conceptId, {String? preferred}) {
    final trimmed = preferred?.trim() ?? '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/assets/')) {
      return trimmed;
    }
    return '';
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

  @visibleForTesting
  static bool isPublicCdnUrl(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed == null || parsed.host.isEmpty) return false;
    if (parsed.scheme != 'http' && parsed.scheme != 'https') return false;
    final host = parsed.host.toLowerCase();
    return host == 'media.talivo.org' || host.endsWith('.r2.dev');
  }

  static Future<Map<String, String>?> _buildHeaders(String url) async {
    if (isPublicCdnUrl(url)) return null;
    final headers = Map<String, String>.from(ApiConfig.getDefaultHeaders());
    final token = await sessionStore.token();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<Uint8List?> getImageBytes(String? rawUrl) async {
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return null;
    final memoryHit = _memoryHitUrl(normalizedUrl);
    if (memoryHit != null) return memoryHit;

    try {
      final headers = await _buildHeaders(normalizedUrl);
      final file = await _cacheManager.getSingleFile(
        normalizedUrl,
        headers: headers ?? const <String, String>{},
      );
      final bytes = await file.readAsBytes();
      _rememberBytes(normalizedUrl, bytes);
      final conceptId = _extractConceptIdFromUrl(normalizedUrl);
      if (conceptId != null) {
        final baseKey = _resolveFullUrl(conceptImagePath(conceptId));
        if (baseKey != null && baseKey != normalizedUrl) {
          _touchUrl(baseKey, bytes);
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
    return _memoryHitUrl(normalizedUrl);
  }

  /// Memory hit by concept id (covers bare `/assets/{id}.webp` and `?v=` keys).
  static Uint8List? getMemoryImageBytesForConcept(int conceptId) {
    if (conceptId <= 0) return null;
    final byId = _memoryBytesByConceptId.remove(conceptId);
    if (byId != null) {
      _memoryBytesByConceptId[conceptId] = byId;
      return byId;
    }
    final baseKey = _resolveFullUrl(conceptImagePath(conceptId));
    if (baseKey == null) return null;
    final direct = _memoryHitUrl(baseKey);
    if (direct != null) return direct;
    final withRevision = normalizeUrl(conceptImagePath(conceptId));
    if (withRevision != null && withRevision != baseKey) {
      return _memoryHitUrl(withRevision);
    }
    return null;
  }

  /// Preload picker bytes for a concept before the server image is available.
  static void warmLocalImageForConcept(int conceptId, Uint8List bytes) {
    if (conceptId <= 0) return;
    _touchConcept(conceptId, bytes);
    final baseKey = _resolveFullUrl(conceptImagePath(conceptId));
    if (baseKey == null) return;
    _touchUrl(baseKey, bytes);
  }

  static bool _skipDiskEviction = false;

  static Future<void> _removeFileQuiet(String url) async {
    if (_skipDiskEviction) return;
    try {
      await _cacheManager.removeFile(url);
    } catch (_) {}
  }

  static void _collectUrlVariants(Set<String> urls, String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return;
    final trimmed = rawUrl.trim();
    urls.add(trimmed);
    final resolved = _resolveFullUrl(trimmed);
    if (resolved == null) return;
    urls.add(resolved);
    urls.add(_stripQuery(resolved));
    final normalized = normalizeUrl(trimmed);
    if (normalized != null) urls.add(normalized);
  }

  static Set<String> _urlsToEvictForConcept(
    int conceptId, {
    String? previousUrl,
  }) {
    final urls = <String>{
      ...?_cachedUrlsByConceptId.remove(conceptId),
    };
    _collectUrlVariants(urls, previousUrl);
    for (final ext in const ['webp', 'jpg']) {
      _collectUrlVariants(urls, '/assets/$conceptId.$ext');
      _collectUrlVariants(
          urls, 'https://media.talivo.org/assets/$conceptId.$ext');
    }
    for (final key in _memoryBytesByUrl.keys.toList()) {
      if (_extractConceptIdFromUrl(key) == conceptId) {
        urls.add(key);
        urls.add(_stripQuery(key));
      }
    }
    return urls;
  }

  static Future<void> evict(String? rawUrl) async {
    final resolved = _resolveFullUrl(rawUrl);
    final conceptId =
        resolved != null ? _extractConceptIdFromUrl(resolved) : null;
    if (conceptId != null) {
      await evictConcept(conceptId, previousUrl: rawUrl);
      return;
    }
    final normalizedUrl = normalizeUrl(rawUrl);
    if (normalizedUrl == null) return;
    _memoryBytesByUrl.remove(normalizedUrl);
    await _removeFileQuiet(normalizedUrl);
  }

  /// Drops memory + disk entries for this concept, including CDN `?v=` URLs.
  static Future<void> evictConcept(
    int conceptId, {
    String? previousUrl,
  }) async {
    final prevRevision = _revisionForConcept(conceptId);
    final urls = _urlsToEvictForConcept(
      conceptId,
      previousUrl: previousUrl,
    );
    _conceptRevisions[conceptId] = prevRevision + 1;
    _memoryBytesByConceptId.remove(conceptId);

    for (final url in urls) {
      _memoryBytesByUrl.remove(url);
      await _removeFileQuiet(url);
      if (prevRevision > 0) {
        final stripped = _stripQuery(url);
        final prevUrl = '$stripped?v=$prevRevision';
        _memoryBytesByUrl.remove(prevUrl);
        await _removeFileQuiet(prevUrl);
      }
    }
  }

  static Future<Uint8List?> refresh(String? rawUrl) async {
    await evict(rawUrl);
    return getImageBytes(rawUrl);
  }

  @visibleForTesting
  static void debugResetMemory() {
    _skipDiskEviction = true;
    _memoryBytesByUrl.clear();
    _memoryBytesByConceptId.clear();
    _conceptRevisions.clear();
    _cachedUrlsByConceptId.clear();
  }

  @visibleForTesting
  static void debugRememberBytes(String url, Uint8List bytes) {
    final key = normalizeUrl(url) ?? url;
    _rememberBytes(key, bytes);
  }

  @visibleForTesting
  static int get debugMemoryUrlCount => _memoryBytesByUrl.length;
}
