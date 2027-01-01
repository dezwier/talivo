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
/// - Most files are small (a page of cards, a board), so they are read and written synchronously:
///   a write is never interleaved with another. One of megabytes (the whole Cards list) goes
///   through [getLarge] and [setLarge], which do the work off the UI thread.
/// - On logout, call [clearForUser] to remove that user's cache.
class ApiResponseCache {
  ApiResponseCache._();
  static final ApiResponseCache instance = ApiResponseCache._();

  static Directory? _debugRoot;

  @visibleForTesting
  static Directory? get debugRoot => _debugRoot;

  Future<Directory>? _root;

  /// Counts the files [setLarge] has in the making, each of its own name.
  int _parts = 0;

  /// A file up to this size is read at once; a larger one by [getLarge] off the UI thread.
  static const int _smallFileBytes = 64 * 1024;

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
    final part = File('${file.path}.tmp');
    _writePart((path: part.path, payload: payload));
    // Renamed into place: the entry is the old one or the new one, never half of it.
    part.renameSync(file.path);
  }

  static void _writePart(({String path, Object payload}) job) {
    final (:path, :payload) = job;
    final entry = {
      'data': payload is String ? payload : jsonEncode(payload),
      'ts': DateTime.now().toIso8601String(),
    };
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(entry), flush: true);
  }

  static T? _parseAt<T>(({String path, T Function(Map<String, dynamic> json) parse}) job) {
    final json = _readMap(File(job.path));
    return json == null ? null : job.parse(json);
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

  /// As [set], with a payload that may be megabytes: encoded and written off the UI thread unless it
  /// is [small]. Nothing is replaced when [unless] says so once it is written; no change can land
  /// between that answer and the entry being there. True when the entry was replaced. Never throws.
  Future<bool> setLarge(
    String name,
    int? userId,
    Object payload, {
    bool small = false,
    bool Function()? unless,
  }) async {
    try {
      final file = await _file(name, userId);
      final part = File('${file.path}.${++_parts}.tmp');
      final job = (path: part.path, payload: payload);
      small ? _writePart(job) : await compute(_writePart, job);
      if (unless?.call() ?? false) {
        part.deleteSync();
        return false;
      }
      part.renameSync(file.path);
      return true;
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.setLarge failed for $name: $error\n$stackTrace');
      return false;
    }
  }

  /// As [getParsed], read and parsed off the UI thread when the file is large: [parse] is a static
  /// function.
  Future<T?> getLarge<T>(String name, int? userId, T Function(Map<String, dynamic> json) parse) async {
    try {
      final file = await _file(name, userId);
      if (!file.existsSync()) return null;
      final job = (path: file.path, parse: parse);
      return file.lengthSync() <= _smallFileBytes ? _parseAt(job) : await compute(_parseAt<T>, job);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.getLarge failed for $name: $error\n$stackTrace');
      return null;
    }
  }

  /// When the entry was written, without reading it; null when there is none. Never later than it
  /// was: a file system may keep whole seconds.
  Future<DateTime?> writtenAt(String name, int? userId) async {
    final file = await _file(name, userId);
    return file.existsSync() ? file.lastModifiedSync() : null;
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

  /// Cache names that store dictionary page-1 payloads for [userId]
  /// (`dictionary` legacy + `dictionary_<native>_<learning>`, each also with the
  /// [CardKind.storageSuffix] of Phrases).
  Future<List<String>> _dictionaryCacheNamesForUser(int? userId) async => [
        for (final name in _entries(await _userDirectory(userId)).keys)
          if (name == 'dictionary' || name.startsWith('dictionary_')) name,
      ];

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
      final root = await _rootDirectory();
      if (root.existsSync()) root.deleteSync(recursive: true);
    } catch (error, stackTrace) {
      debugPrint('ApiResponseCache.clearAll failed: $error\n$stackTrace');
    }
  }
}
