import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// The whole Cards list kept on the device, per user, subject and language pair, as the API sent
/// it. It is never patched: a change of the learner's cards makes it due ([markDue]), and a due list
/// is fetched again. The time of its file says when it was fetched.
class CardsListStore {
  CardsListStore._();

  static const Duration _maxAge = Duration(hours: 24);

  /// As many cards as the first page of the list, which is written at once too.
  static const int _fewItems = 20;

  /// Counts the calls of [markDue], and tells of each.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static String nameOf(CardKind kind, String native, String learning) =>
      'cards_all${kind.storageSuffix}_${_code(native)}_${_code(learning)}';

  static String _code(String language) => language.trim().toLowerCase();

  static String _dueKey(int userId) => 'cards_lists_due_v1_$userId';

  /// The kept cards; null when there are none or the file cannot be read.
  static Future<List<PairedDictionaryItem>?> read({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
  }) =>
      ApiResponseCache.instance.getLarge(nameOf(kind, native, learning), userId, _parse);

  static List<PairedDictionaryItem> _parse(Map<String, dynamic> json) =>
      [for (final item in json['items'] as List) PairedDictionaryItem.fromJson(item as Map<String, dynamic>)];

  /// Replaces the kept cards; not when [unless] says so at the last moment. True when they were
  /// replaced. Never throws.
  static Future<bool> write({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
    required List<Map<String, dynamic>> items,
    bool Function()? unless,
  }) =>
      ApiResponseCache.instance.setLarge(
        nameOf(kind, native, learning),
        userId,
        {
          'kind': kind.name,
          'lang_native': _code(native),
          'lang_learning': _code(learning),
          'total': items.length,
          'items': items,
        },
        small: items.length <= _fewItems,
        unless: unless,
      );

  /// Whether the list is to be fetched: there is none, it is a day old, a card changed since, or its
  /// time is still to come (the clock was set back).
  static Future<bool> isDue({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final changed = prefs.getInt(_dueKey(userId));
    if (changed != null && changed > now.microsecondsSinceEpoch) {
      // Also from before the clock was set back: no fetch would ever come after it.
      await prefs.setInt(_dueKey(userId), now.microsecondsSinceEpoch);
      return true;
    }
    final fetched = await ApiResponseCache.instance.writtenAt(nameOf(kind, native, learning), userId);
    if (fetched == null || fetched.isAfter(now) || now.difference(fetched) >= _maxAge) return true;
    return changed != null && fetched.microsecondsSinceEpoch <= changed;
  }

  /// A card or deck of [userId] changed: all their kept lists are due. Never throws.
  static Future<void> markDue(int userId) async {
    final now = DateTime.now().microsecondsSinceEpoch;
    changes.value++; // at once: a fetch under way must not write what it has
    try {
      await (await SharedPreferences.getInstance()).setInt(_dueKey(userId), now);
    } catch (error) {
      debugPrint('CardsListStore.markDue failed: $error');
    }
  }
}
