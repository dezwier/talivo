import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';

enum ConceptFilterSheetPrefsScope {
  learn,
  cards,
}

/// Local persistence for concept filter sheet state, keyed by user id and learning language.
class ConceptFilterSheetPrefsStore {
  factory ConceptFilterSheetPrefsStore.forScope(
    ConceptFilterSheetPrefsScope scope,
  ) {
    switch (scope) {
      case ConceptFilterSheetPrefsScope.learn:
        return ConceptFilterSheetPrefsStore(
          storageKeyPrefix: 'learn_filter_sheet_v2_',
          legacyStorageKeyPrefix: 'learn_topic_filter_v1_',
        );
      case ConceptFilterSheetPrefsScope.cards:
        return ConceptFilterSheetPrefsStore(
          storageKeyPrefix: 'cards_filter_sheet_v1_',
        );
    }
  }

  ConceptFilterSheetPrefsStore({
    required String storageKeyPrefix,
    String? legacyStorageKeyPrefix,
  })  : _storageKeyPrefix = storageKeyPrefix,
        _legacyStorageKeyPrefix = legacyStorageKeyPrefix;

  final String _storageKeyPrefix;
  final String? _legacyStorageKeyPrefix;

  String _storageKey(int userId, String learningLanguageCode) =>
      '$_storageKeyPrefix${userId}_$learningLanguageCode';

  String? _legacyKey(int userId, String learningLanguageCode) {
    final prefix = _legacyStorageKeyPrefix;
    if (prefix == null) return null;
    return '$prefix${userId}_$learningLanguageCode';
  }

  Future<ConceptFilterSheetPrefs?> load(
    int userId,
    String learningLanguageCode,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final storageRaw =
        prefs.getString(_storageKey(userId, learningLanguageCode));
    if (storageRaw != null && storageRaw.isNotEmpty) {
      try {
        final map = jsonDecode(storageRaw) as Map<String, dynamic>;
        return ConceptFilterSheetPrefs.fromJson(map);
      } catch (_) {
        return null;
      }
    }
    final legacyKey = _legacyKey(userId, learningLanguageCode);
    if (legacyKey == null) return null;
    final legacyRaw = prefs.getString(legacyKey);
    if (legacyRaw == null || legacyRaw.isEmpty) return null;
    try {
      final map = jsonDecode(legacyRaw) as Map<String, dynamic>;
      return ConceptFilterSheetPrefs.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required ConceptFilterSheetPrefs prefs,
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _storageKey(userId, learningLanguageCode),
      jsonEncode(prefs.toJson()),
    );
    final legacyKey = _legacyKey(userId, learningLanguageCode);
    if (legacyKey != null) {
      await sp.remove(legacyKey);
    }
  }
}

/// A deck the user just followed is on in their saved Cards and Learn filters
/// for [learningLanguageCode] (a filter on every deck already has it).
Future<void> selectFollowedDeckInSavedFilters({
  required int userId,
  required String learningLanguageCode,
  required int topicId,
}) async {
  for (final scope in ConceptFilterSheetPrefsScope.values) {
    final store = ConceptFilterSheetPrefsStore.forScope(scope);
    final prefs = await store.load(userId, learningLanguageCode);
    if (prefs == null ||
        prefs.topicMode == ConceptTopicFilterMode.all ||
        prefs.topicIds.contains(topicId)) {
      continue;
    }
    await store.save(
      userId: userId,
      learningLanguageCode: learningLanguageCode,
      prefs: prefs.withTopicIds({...prefs.topicIds, topicId}),
    );
  }
}
