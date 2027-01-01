import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Prefix of the keys of the entries that used to live in SharedPreferences.
const String _oldKeyPrefix = 'api_cache_';

/// An answer of the API, parsed, and how to keep it on the device for a user: for whoever asked to
/// do when it still wants it. [ApiResponseCache.getParsed] reads it again.
///
/// It is `outdated` for a user whose kept entry was changed by [ApiResponseCache.patch] after it was
/// asked for: it does not know of that change, so it is not to be shown, and `keep` does nothing.
typedef ApiAnswer<T> = ({
  T value,
  bool Function(int userId) outdated,
  Future<void> Function(int userId) keep,
});

/// Persistent cache for API responses, one JSON file per entry:
/// `<application support>/api_cache/<userId or 0>/<name>.json`. Used for cold start and
/// without a connection: show the last known data, then replace it from the API.
///
/// - Entries are per user.
/// - An entry is kept until it is replaced or removed; [get] takes an optional ttl.
/// - The files are small, so they are read and written synchronously: a write is never
///   interleaved with another.
/// - On logout, call [clearForUser] to remove that user's cache.
class ApiResponseCache {
  ApiResponseCache._();
  static final ApiResponseCache instance = ApiResponseCache._();

  static Directory? _debugRoot;
  Future<Directory>? _root;

  /// Counts the patches; [_patchedAt] has the count at which an entry (by `user/name`) was last
  /// patched. Only for answers on their way, so it need not outlive the app.
  int _patches = 0;
  final Map<String, int> _patchedAt = {};

  /// Tests keep the cache in [root]; null: back to the device folder.
  @visibleForTesting
  static void debugUseDirectory(Directory? root) {
    _debugRoot = root;
    instance._root = null;
  }

  Future<Directory> _rootDirectory() => _root ??= _openRoot();

  Future<Directory> _openRoot() async {
    unawaited(_removeOldEntries()); // nothing read here is there
    try {
      return _debugRoot ??
          Directory('${(await getApplicationSupportDirectory()).path}/api_cache');
    } catch (_) {
      _root = null; // The next call tries again.
      rethrow;
    }
  }

  /// Removes what the cache kept in SharedPreferences. Failing at that does not stop it.
  Future<void> _removeOldEntries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key.startsWith(_oldKeyPrefix)) await prefs.remove(key);
      }
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache: old entries not removed: $error\n$stackTrace');
    }
  }

  static String _safeName(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  Future<Directory> _userDirectory(int? userId) async =>
      Directory('${(await _rootDirectory()).path}/${userId ?? 0}');

  Future<File> _file(String name, int? userId) async =>
      File('${(await _userDirectory(userId)).path}/${_safeName(name)}.json');

  /// The entries in [directory] by their name.
  Map<String, File> _entries(Directory directory) {
    if (!directory.existsSync()) return const {};
    return {
      for (final file in directory.listSync().whereType<File>())
        if (file.path.endsWith('.json'))
          file.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), ''): file,
    };
  }

  static String? _read(File file, {Duration? ttl}) {
    if (!file.existsSync()) return null;
    final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>?;
    if (map == null) return null;
    final data = map['data'];
    final ts = map['ts'];
    if (data == null || ts == null) return null;
    final storedAt = DateTime.tryParse(ts as String);
    if (storedAt == null || (ttl != null && DateTime.now().difference(storedAt) > ttl)) {
      return null;
    }
    return data is String ? data : jsonEncode(data);
  }

  /// The JSON map in [file]; null when there is none, or none that can be read.
  static Map<String, dynamic>? _readMap(File file) {
    try {
      final raw = _read(file);
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (error) {
      debugPrint('ApiResponseCache: ${file.path} is unreadable: $error');
      return null;
    }
  }

  static void _write(File file, Object payload) {
    final entry = {
      'data': payload is String ? payload : jsonEncode(payload),
      'ts': DateTime.now().toIso8601String(),
    };
    file.parent.createSync(recursive: true);
    // Renamed into place: the entry is the old one or the new one, never half of it.
    File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode(entry), flush: true)
      ..renameSync(file.path);
  }

  /// The cached JSON payload, or null. With a [ttl], also null when the entry is older.
  Future<String?> get(String name, int? userId, {Duration? ttl}) async {
    try {
      return _read(await _file(name, userId), ttl: ttl);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.get failed for $name: $error\n$stackTrace');
      return null;
    }
  }

  /// The entry as [parse] makes it from its JSON map; null when there is none, or none it can read.
  Future<T?> getParsed<T>(String name, int? userId, T Function(Map<String, dynamic> json) parse) async {
    final raw = await get(name, userId);
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error) {
      debugPrint('ApiResponseCache.getParsed: $name is unreadable: $error');
      return null;
    }
  }

  /// Sends [request], which the API answers with a JSON map: as [parse] makes it, to keep as [name].
  Future<ApiAnswer<T>> ask<T>(
    String name,
    Future<dynamic> Function() request,
    T Function(Map<String, dynamic> json) parse,
  ) async {
    final askedAt = _patches;
    final json = Map<String, dynamic>.from(await request() as Map);
    bool outdated(int userId) => (_patchedAt['$userId/$name'] ?? 0) > askedAt;
    return (
      value: parse(json),
      outdated: outdated,
      keep: (int userId) => _store(name, userId, json, unless: () => outdated(userId)),
    );
  }

  /// Changes the JSON map kept as [name] with [change]; nothing when there is none, or none that
  /// can be read or changed. With [orElse] that map is changed and kept then. An answer asked for
  /// before this does not undo it ([ApiAnswer]). Never throws.
  Future<void> patch(
    String name,
    int userId,
    void Function(Map<String, dynamic> json) change, {
    Map<String, dynamic> Function()? orElse,
  }) async {
    final at = ++_patches;
    try {
      final file = await _file(name, userId);
      // From here to the write in one go: nothing else is written in between.
      final json = _readMap(file) ?? orElse?.call();
      if (json == null) return;
      change(json);
      _write(file, json);
      _patchedAt['$userId/$name'] = at;
    } catch (error) {
      debugPrint('ApiResponseCache.patch failed for $name: $error');
    }
  }

  /// Stores a JSON-serializable payload (will be encoded if not already a string).
  Future<void> set(String name, int? userId, Object payload) => _store(name, userId, payload);

  /// Nothing is written when [unless] says so at the moment of writing.
  Future<void> _store(String name, int? userId, Object payload, {bool Function()? unless}) async {
    try {
      final file = await _file(name, userId);
      if (unless?.call() ?? false) return;
      _write(file, payload);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.set failed for $name: $error\n$stackTrace');
    }
  }

  /// Removes one entry.
  Future<void> remove(String name, int? userId) async {
    try {
      final file = await _file(name, userId);
      if (file.existsSync()) file.deleteSync();
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.remove failed for $name: $error\n$stackTrace');
    }
  }

  /// Removes all cache entries for the given user. Call on logout.
  /// [userId] may be null for anonymous; we still clear keys that use 0.
  Future<void> clearForUser(int? userId) async {
    try {
      final directory = await _userDirectory(userId);
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.clearForUser failed for user=$userId: $error\n$stackTrace',
      );
    }
  }

  /// Removes filter-sheet topic count entries (`filter_tc_*`) for [userId].
  Future<void> removeFilterTopicCountsForUser(int? userId) async {
    try {
      for (final entry in _entries(await _userDirectory(userId)).entries) {
        if (entry.key.startsWith('filter_tc_')) entry.value.deleteSync();
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeFilterTopicCountsForUser failed user=$userId: $error\n$stackTrace',
      );
    }
  }

  /// Removes entries whose cache [name] is `gb_<lemmaId>_<lang>` for any language and user.
  /// Used when lemma text changes so stale grammar breakdown is not read from disk.
  Future<void> removeGrammarBreakdownForLemma(int lemmaId) async {
    if (lemmaId <= 0) return;
    try {
      final root = await _rootDirectory();
      if (!root.existsSync()) return;
      for (final user in root.listSync().whereType<Directory>()) {
        for (final entry in _entries(user).entries) {
          if (entry.key.startsWith('gb_${lemmaId}_')) entry.value.deleteSync();
        }
      }
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeGrammarBreakdownForLemma failed lemma=$lemmaId: $error\n$stackTrace',
      );
    }
  }

  /// Counts the cards changed in or removed from the kept lists. A list asked for before a change
  /// may not know of it.
  int get dictionaryChanges => _dictionaryChanges;
  int _dictionaryChanges = 0;

  /// Runs [change] on every kept Cards list of [userId] and writes those it says it changed; true
  /// when there was one. The lists: the first page per language pair (`dictionary_<native>_<learning>`,
  /// or the legacy `dictionary`, with the [CardKind.storageSuffix] of Phrases) and the whole list
  /// (`dictionary_all...`, `CardsListStore`). Nothing else is written in between.
  Future<bool> _changeDictionaryLists(
    int? userId,
    bool Function(String name, Map<String, dynamic> json) change,
  ) async {
    _dictionaryChanges++;
    final directory = await _userDirectory(userId);
    var changedAny = false;
    for (final MapEntry(key: name, value: file) in _entries(directory).entries) {
      if (name != 'dictionary' && !name.startsWith('dictionary_')) continue;
      final json = _readMap(file);
      if (json == null || !change(name, json)) continue;
      _write(file, json);
      changedAny = true;
    }
    return changedAny;
  }

  static int? _conceptIdOf(Object? item) => switch (item) {
        {'concept_id': final num id} => id.toInt(),
        _ => null,
      };

  static void _addToTotal(Map<String, dynamic> json, int count) {
    if (json['total'] case final num total) json['total'] = math.max(0, total.toInt() + count);
  }

  /// Takes the concept out of a kept list; false when it is not in it.
  static bool _removeConcept(Map<String, dynamic> json, int conceptId) {
    final items = json['items'] as List<dynamic>? ?? <dynamic>[];
    final before = items.length;
    items.removeWhere((item) => _conceptIdOf(item) == conceptId);
    if (items.length == before) return false;
    _addToTotal(json, -1);
    return true;
  }

  /// Drops one concept from every kept Cards list, if present.
  Future<bool> removeConceptFromDictionary(int? userId, int conceptId) async {
    if (conceptId <= 0) return false;
    try {
      return await _changeDictionaryLists(userId, (_, json) => _removeConcept(json, conceptId));
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.removeConceptFromDictionary failed concept=$conceptId: $error\n$stackTrace',
      );
      return false;
    }
  }

  /// Replaces or inserts a concept in the kept Cards lists of its kind, and takes it out of those of
  /// the other kind (it was moved).
  ///
  /// [pair]: the languages [itemJson] was asked for; a list of another pair is left as it is, for the
  /// item does not have its words. When no list of the kind exists, writes the legacy `dictionary`
  /// key (callers that know the active pair should prefer writing via DictionaryController cache).
  Future<void> upsertDictionaryConcept(
    int? userId,
    Map<String, dynamic> itemJson, {
    ({String native, String learning})? pair,
  }) async {
    final id = _conceptIdOf(itemJson) ?? 0;
    if (id <= 0) return;
    bool isOfPair(Map<String, dynamic> json) {
      final native = json['lang_native'];
      final learning = json['lang_learning'];
      if (pair == null || native is! String || learning is! String) return true;
      return _sameLanguage(native, pair.native) && _sameLanguage(learning, pair.learning);
    }

    try {
      final kind = CardKind.fromApi(itemJson['kind'] as String?);
      var hasListOfKind = false;
      await _changeDictionaryLists(userId, (name, json) {
        if (_kindOfList(name, json) != kind) return _removeConcept(json, id);
        hasListOfKind = true;
        if (!isOfPair(json)) return false;
        final items = json['items'] as List<dynamic>? ?? <dynamic>[];
        final index = items.indexWhere((item) => _conceptIdOf(item) == id);
        if (index >= 0) {
          items[index] = itemJson;
        } else {
          items.insert(0, itemJson);
          _addToTotal(json, 1);
        }
        json['items'] = items;
        return true;
      });
      if (hasListOfKind) return;
      await set('dictionary${kind.storageSuffix}', userId, {
        'items': <dynamic>[itemJson],
        'page': 1,
        'total': 1,
        'has_next': false,
      });
    } catch (error, stackTrace) {
      debugPrint(
        'ApiResponseCache.upsertDictionaryConcept failed concept=$id: $error\n$stackTrace',
      );
    }
  }

  static bool _sameLanguage(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

  /// The whole list says its kind; the name of a first page ends with it.
  static CardKind _kindOfList(String name, Map<String, dynamic> json) {
    if (json['kind'] case final String kind) return CardKind.fromApi(kind);
    return name.endsWith(CardKind.sentences.storageSuffix) ? CardKind.sentences : CardKind.words;
  }

  /// Removes all API cache entries (all users). Use for testing or global clear.
  Future<void> clearAll() async {
    try {
      final root = await _rootDirectory();
      if (root.existsSync()) root.deleteSync(recursive: true);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.clearAll failed: $error\n$stackTrace');
    }
  }
}
