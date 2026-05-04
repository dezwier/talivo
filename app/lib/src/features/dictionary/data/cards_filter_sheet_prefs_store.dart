import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';

/// Local persistence for Cards (dictionary) filter sheet, per user and learning language.
class CardsFilterSheetPrefsStore {
  static const String _v1Prefix = 'cards_filter_sheet_v1_';

  static String _key(int userId, String learningLanguageCode) =>
      '$_v1Prefix${userId}_$learningLanguageCode';

  Future<ConceptFilterSheetPrefs?> load(
    int userId,
    String learningLanguageCode,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, learningLanguageCode));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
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
    await sp.setString(_key(userId, learningLanguageCode), jsonEncode(prefs.toJson()));
  }
}
