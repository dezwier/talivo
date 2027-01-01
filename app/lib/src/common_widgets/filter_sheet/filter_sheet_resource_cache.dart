import 'dart:async';
import 'dart:convert';

import 'package:archipelago/src/constants/visible_language_scripts.dart';
import 'package:archipelago/src/constants/filter_sheet_cache_ttl.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Mutable set shared between filter trailing and apply callback.
class FilterSheetPendingScriptCodes {
  FilterSheetPendingScriptCodes(Set<String> initial)
      : codes = Set<String>.from(initial);

  final Set<String> codes;
}

class _Stamped<T> {
  _Stamped(this.value, this.storedAt);
  final T value;
  final DateTime storedAt;

  bool isFresh(Duration ttl) =>
      DateTime.now().difference(storedAt) <= ttl;
}

/// In-memory (+ optional persistent) cache for filter sheet network payloads.
class FilterSheetResourceCache {
  FilterSheetResourceCache._();
  static final FilterSheetResourceCache instance = FilterSheetResourceCache._();

  final Map<String, _Stamped<Map<int, int>>> _topicCounts = {};
  final Map<String, _Stamped<List<Map<String, dynamic>>>> _languageScripts = {};
  final Map<int, DateTime> _lastLearnTopicsRefreshCompleted = {};

  static String topicCountsStorageName(
    List<String> languageCodes,
    List<int> sortedTopicIds,
  ) {
    final sortedLangs = [...languageCodes]..sort();
    return 'filter_tc_${_digest('${sortedLangs.join(',')}|${sortedTopicIds.join(',')}')}';
  }

  /// 32-bit FNV-1a in hex. It names a file, so it is the same in every run, unlike
  /// [Object.hashAll].
  static String _digest(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static List<int> sortedTopicIds(Iterable<Topic> topics) {
    final ids = topics.map((t) => t.id).toList()..sort();
    return ids;
  }

  String _topicCountsMemKey(
    int? userId,
    List<String> languageCodes,
    List<Topic> topics,
  ) {
    final sortedLangs = [...languageCodes]..sort();
    return '${userId ?? 0}_lng_${sortedLangs.join('_')}_t_${Object.hashAll(sortedTopicIds(topics))}';
  }

  String _scriptsMemKey(String languageCode) =>
      'v3_${languageCode.trim().toLowerCase()}';

  /// Synchronous last-known topic counts for instant sheet paint.
  Map<int, int>? peekTopicCounts(
    int? userId,
    List<String> languageCodes,
    List<Topic> topics,
  ) {
    if (languageCodes.isEmpty) return null;
    final e =
        _topicCounts[_topicCountsMemKey(userId, languageCodes, topics)];
    if (e == null || !e.isFresh(FilterSheetCacheTtl.topicCounts)) {
      return null;
    }
    return Map<int, int>.from(e.value);
  }

  /// Clears cached per-topic counts so the next filter sheet open refetches.
  void invalidateTopicCountsForUser(int? userId) {
    final prefix = '${userId ?? 0}_';
    _topicCounts.removeWhere((key, _) => key.startsWith(prefix));
  }

  /// Memory + disk topic-count cache for [userId].
  void invalidateTopicCounts(int? userId) {
    invalidateTopicCountsForUser(userId);
    unawaited(ApiResponseCache.instance.removeFilterTopicCountsForUser(userId));
  }

  void putTopicCounts(
    int? userId,
    List<String> languageCodes,
    List<Topic> topics,
    Map<int, int> counts,
  ) {
    if (languageCodes.isEmpty) return;
    final key = _topicCountsMemKey(userId, languageCodes, topics);
    _topicCounts[key] = _Stamped(Map<int, int>.from(counts), DateTime.now());
    final ids = sortedTopicIds(topics);
    final name = topicCountsStorageName(languageCodes, ids);
    final payload = jsonEncode(
      counts.map((k, v) => MapEntry(k.toString(), v)),
    );
    ApiResponseCache.instance.set(name, userId, payload);
  }

  /// Disk-backed counts when memory is cold (async). [ttl] null: of any age.
  Future<Map<int, int>?> readTopicCountsFromDisk(
    int? userId,
    List<String> languageCodes,
    List<Topic> topics, {
    Duration? ttl = FilterSheetCacheTtl.topicCounts,
  }) async {
    if (languageCodes.isEmpty) return null;
    final ids = sortedTopicIds(topics);
    final name = topicCountsStorageName(languageCodes, ids);
    final raw = await ApiResponseCache.instance.get(
      name,
      userId,
      ttl: ttl,
    );
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>?;
      if (map == null) return null;
      return map.map(
        (k, v) => MapEntry(int.parse(k), (v as num).toInt()),
      );
    } catch (_) {
      return null;
    }
  }

  /// New counts from [request], kept for next time. When it fails (it throws or answers
  /// nothing), the kept counts of any age.
  Future<Map<int, int>?> fetchTopicCounts(
    int? userId,
    List<String> languageCodes,
    List<Topic> topics,
    Future<Map<int, int>?> Function() request,
  ) async {
    Map<int, int>? fresh;
    try {
      fresh = await request();
    } catch (_) {}
    if (fresh == null || fresh.isEmpty) {
      return readTopicCountsFromDisk(userId, languageCodes, topics, ttl: null);
    }
    putTopicCounts(userId, languageCodes, topics, fresh);
    return fresh;
  }

  /// `null` = miss or stale; empty list = valid cached empty response.
  List<Map<String, dynamic>>? peekLanguageScripts(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    final e = _languageScripts[_scriptsMemKey(code)];
    if (e == null || !e.isFresh(FilterSheetCacheTtl.languageScripts)) {
      return null;
    }
    return visibleLanguageScriptRows(
      List<Map<String, dynamic>>.from(
        e.value.map((m) => Map<String, dynamic>.from(m)),
      ),
    );
  }

  void putLanguageScripts(
    String languageCode,
    List<Map<String, dynamic>> rows,
  ) {
    final code = languageCode.trim().toLowerCase();
    if (code.isEmpty) return;
    final copy = visibleLanguageScriptRows(
      rows.map((m) => Map<String, dynamic>.from(m)).toList(),
    );
    _languageScripts[_scriptsMemKey(code)] =
        _Stamped(copy, DateTime.now());
    final name = 'filter_lang_scripts_v3_$code';
    ApiResponseCache.instance.set(name, 0, jsonEncode(copy));
  }

  /// [ttl] null: of any age.
  Future<List<Map<String, dynamic>>?> readLanguageScriptsFromDisk(
    String languageCode, {
    Duration? ttl = FilterSheetCacheTtl.languageScripts,
  }) async {
    final code = languageCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    final name = 'filter_lang_scripts_v3_$code';
    final raw = await ApiResponseCache.instance.get(
      name,
      0,
      ttl: ttl,
    );
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw) as List<dynamic>?;
      if (list == null) return null;
      return list
          .map((e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  bool shouldBackgroundRefreshTopicsForLearn(int? userId) {
    if (userId == null) return false;
    final t = _lastLearnTopicsRefreshCompleted[userId];
    if (t == null) return true;
    return DateTime.now().difference(t) >
        FilterSheetCacheTtl.topicsFullRefresh;
  }

  void markLearnTopicsRefreshCompleted(int userId) {
    _lastLearnTopicsRefreshCompleted[userId] = DateTime.now();
  }

  /// The scripts of a language: from memory, the disk or the API. When the request fails, or
  /// without one (not [online]), the kept ones of any age; none kept: no rows, which are not kept.
  Future<List<Map<String, dynamic>>> loadLanguageScripts(String languageCode, {bool online = true}) async {
    final peeked = peekLanguageScripts(languageCode);
    if (peeked != null && peeked.isNotEmpty) return peeked;
    var rows = await readLanguageScriptsFromDisk(languageCode);
    if (rows == null || rows.isEmpty) {
      // Answers no rows when the request fails.
      rows = online
          ? await LearnService.getLanguageScripts(languageCode: languageCode)
          : const <Map<String, dynamic>>[];
      if (rows.isEmpty) {
        return await readLanguageScriptsFromDisk(languageCode, ttl: null) ?? rows;
      }
    }
    putLanguageScripts(languageCode, rows);
    return rows;
  }

  /// Warm script cache when learning language is known (e.g. dictionary hub).
  Future<void> prefetchLanguageScripts(String? languageCode) async {
    final code = languageCode?.trim().toLowerCase() ?? '';
    if (code.isEmpty) return;
    await loadLanguageScripts(code);
  }
}
