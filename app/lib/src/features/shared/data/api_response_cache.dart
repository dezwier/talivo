import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Prefix for all API cache keys. Used for scoping and clear-on-logout.
const String _keyPrefix = 'api_cache_';

/// Default TTL: 24 hours. Entries older than this are treated as stale.
const Duration _defaultTtl = Duration(hours: 24);

/// Persistent cache for API responses. Used for cold start: show last known
/// data immediately, then refresh from API and replace.
///
/// - Keys include user id so cache is per user.
/// - Optional TTL (default 24h); entries older than TTL are not returned.
/// - On logout, call [clearForUser] to remove that user's cache.
class ApiResponseCache {
  ApiResponseCache._();
  static final ApiResponseCache instance = ApiResponseCache._();

  String _key(String name, int? userId) {
    return '$_keyPrefix${name}_${userId ?? 0}';
  }

  /// Returns cached JSON payload if present and not expired; otherwise null.
  Future<String?> get(String name, int? userId,
      {Duration ttl = _defaultTtl}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(name, userId));
      if (raw == null) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>?;
      if (map == null) return null;
      final data = map['data'];
      final ts = map['ts'];
      if (data == null || ts == null) return null;
      final storedAt = DateTime.tryParse(ts as String);
      if (storedAt == null || DateTime.now().difference(storedAt) > ttl) {
        return null;
      }
      return data is String ? data : jsonEncode(data);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.get failed for $name: $error\n$stackTrace');
      return null;
    }
  }

  /// Stores a JSON-serializable payload (will be encoded if not already a string).
  Future<void> set(String name, int? userId, Object payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dataJson = payload is String ? payload : jsonEncode(payload);
      final entry = {
        'data': dataJson,
        'ts': DateTime.now().toIso8601String(),
      };
      await prefs.setString(_key(name, userId), jsonEncode(entry));
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.set failed for $name: $error\n$stackTrace');
    }
  }

  /// Removes all cache entries for the given user. Call on logout.
  /// [userId] may be null for anonymous; we still clear keys that use 0.
  Future<void> clearForUser(int? userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = userId ?? 0;
      for (final key in prefs.getKeys()) {
        if (key.startsWith(_keyPrefix) && key.endsWith('_$id')) {
          await prefs.remove(key);
        }
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.clearForUser failed for user=$userId: $error\n$stackTrace',
      );
    }
  }

  /// Removes filter-sheet topic count entries (`filter_tc_*`) for [userId].
  Future<void> removeFilterTopicCountsForUser(int? userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = userId ?? 0;
      final suffix = '_$id';
      for (final key in prefs.getKeys()) {
        if (key.startsWith('$_keyPrefix' 'filter_tc_') &&
            key.endsWith(suffix)) {
          await prefs.remove(key);
        }
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeFilterTopicCountsForUser failed user=$userId: $error\n$stackTrace',
      );
    }
  }

  /// Removes entries whose cache [name] is `gb_<lemmaId>_<lang>` for any language and user suffix.
  /// Used when lemma text changes so stale grammar breakdown is not read from disk.
  Future<void> removeGrammarBreakdownForLemma(int lemmaId) async {
    if (lemmaId <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final needle = '$_keyPrefix' 'gb_$lemmaId' '_';
      for (final key in prefs.getKeys()) {
        if (key.startsWith(needle)) {
          await prefs.remove(key);
        }
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeGrammarBreakdownForLemma failed lemma=$lemmaId: $error\n$stackTrace',
      );
    }
  }

  /// Cache names that store dictionary page-1 payloads for [userId]
  /// (`dictionary` legacy + `dictionary_<native>_<learning>`, each also with the
  /// [CardKind.storageSuffix] of Phrases).
  Future<List<String>> _dictionaryCacheNamesForUser(int? userId) async {
    final prefs = await SharedPreferences.getInstance();
    final id = userId ?? 0;
    final suffix = '_$id';
    const prefix = _keyPrefix;
    final names = <String>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(prefix) || !key.endsWith(suffix)) continue;
      final withoutPrefix = key.substring(prefix.length);
      final name = withoutPrefix.substring(
        0,
        withoutPrefix.length - suffix.length,
      );
      if (name == 'dictionary' || name.startsWith('dictionary_')) {
        names.add(name);
      }
    }
    return names.toList(growable: false);
  }

  /// Drops one concept from every cached dictionary page-1 payload, if present.
  Future<bool> removeConceptFromDictionary(int? userId, int conceptId) async {
    if (conceptId <= 0) return false;
    try {
      var changedAny = false;
      for (final name in await _dictionaryCacheNamesForUser(userId)) {
        final raw = await get(name, userId);
        if (raw == null || raw.isEmpty) continue;
        final decoded = jsonDecode(raw) as Map<String, dynamic>?;
        if (decoded == null) continue;
        final items = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
        final before = items.length;
        items.removeWhere((entry) {
          if (entry is! Map<String, dynamic>) return false;
          final id = entry['concept_id'];
          if (id is int) return id == conceptId;
          if (id is num) return id.toInt() == conceptId;
          return false;
        });
        if (items.length == before) continue;
        decoded['items'] = items;
        final total = decoded['total'];
        if (total is int) {
          decoded['total'] = math.max(0, total - 1);
        } else if (total is num) {
          decoded['total'] = math.max(0, total.toInt() - 1);
        }
        await set(name, userId, jsonEncode(decoded));
        changedAny = true;
      }
      return changedAny;
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeConceptFromDictionary failed concept=$conceptId: $error\n$stackTrace',
      );
      return false;
    }
  }

  /// Replaces or inserts a concept in cached dictionary list payloads.
  ///
  /// Updates every `dictionary*` entry of the concept's kind for the user; when none exist,
  /// writes the legacy `dictionary` key (callers that know the active pair should prefer
  /// writing via DictionaryController cache).
  Future<void> upsertDictionaryConcept(
    int? userId,
    Map<String, dynamic> itemJson,
  ) async {
    final conceptId = itemJson['concept_id'];
    if (conceptId is! int && conceptId is! num) return;
    final id = conceptId is int ? conceptId : conceptId.toInt();
    if (id <= 0) return;
    try {
      final kind = CardKind.fromApi(itemJson['kind'] as String?);
      final names = [
        for (final name in await _dictionaryCacheNamesForUser(userId))
          if (name.endsWith(CardKind.sentences.storageSuffix) == (kind == CardKind.sentences)) name,
      ];
      final targets = names.isEmpty ? <String>['dictionary${kind.storageSuffix}'] : names;
      for (final name in targets) {
        Map<String, dynamic> decoded;
        final raw = await get(name, userId);
        if (raw == null || raw.isEmpty) {
          decoded = {
            'items': <dynamic>[itemJson],
            'page': 1,
            'total': 1,
            'has_next': false,
          };
        } else {
          decoded =
              jsonDecode(raw) as Map<String, dynamic>? ?? <String, dynamic>{};
          final items = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
          final index = items.indexWhere((entry) {
            if (entry is! Map<String, dynamic>) return false;
            final cid = entry['concept_id'];
            if (cid is int) return cid == id;
            if (cid is num) return cid.toInt() == id;
            return false;
          });
          if (index >= 0) {
            items[index] = itemJson;
          } else {
            items.insert(0, itemJson);
            final total = decoded['total'];
            if (total is int) {
              decoded['total'] = total + 1;
            } else if (total is num) {
              decoded['total'] = total.toInt() + 1;
            }
          }
          decoded['items'] = items;
        }
        await set(name, userId, jsonEncode(decoded));
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.upsertDictionaryConcept failed concept=$id: $error\n$stackTrace',
      );
    }
  }

  /// Removes all API cache entries (all users). Use for testing or global clear.
  Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key.startsWith(_keyPrefix)) {
          await prefs.remove(key);
        }
      }
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.clearAll failed: $error\n$stackTrace');
    }
  }
}
