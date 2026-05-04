import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';

typedef LearnTopicFilterMode = ConceptTopicFilterMode;
typedef LearnFilterSheetPrefs = ConceptFilterSheetPrefs;

/// Local persistence for Learn filter sheet, keyed by user id and learning language code.
class LearnFilterSheetPrefsStore {
  static const String _v2Prefix = 'learn_filter_sheet_v2_';
  static const String _v1LegacyPrefix = 'learn_topic_filter_v1_';

  static String _v2Key(int userId, String learningLanguageCode) =>
      '$_v2Prefix${userId}_$learningLanguageCode';

  static String _v1LegacyKey(int userId, String learningLanguageCode) =>
      '$_v1LegacyPrefix${userId}_$learningLanguageCode';

  Future<LearnFilterSheetPrefs?> load(
      int userId, String learningLanguageCode) async {
    final prefs = await SharedPreferences.getInstance();
    final v2Raw = prefs.getString(_v2Key(userId, learningLanguageCode));
    if (v2Raw != null && v2Raw.isNotEmpty) {
      try {
        final map = jsonDecode(v2Raw) as Map<String, dynamic>;
        return ConceptFilterSheetPrefs.fromJson(map);
      } catch (_) {
        return null;
      }
    }
    final v1Raw = prefs.getString(_v1LegacyKey(userId, learningLanguageCode));
    if (v1Raw != null && v1Raw.isNotEmpty) {
      try {
        final map = jsonDecode(v1Raw) as Map<String, dynamic>;
        return ConceptFilterSheetPrefs.fromJson(map);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required LearnFilterSheetPrefs prefs,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final key = _v2Key(userId, learningLanguageCode);
    await sp.setString(key, jsonEncode(prefs.toJson()));
    await sp.remove(_v1LegacyKey(userId, learningLanguageCode));
  }
}
