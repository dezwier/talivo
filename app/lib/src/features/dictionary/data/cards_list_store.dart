import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// The whole Cards list kept on the device, per user, subject and language pair, as the API sent
/// it. [ApiResponseCache.upsertDictionaryConcept] and [ApiResponseCache.removeConceptFromDictionary]
/// keep it right when a card changes: its name starts as those of the first pages do.
class CardsListStore {
  CardsListStore._();

  static String nameOf(CardKind kind, String native, String learning) =>
      'dictionary_all${kind.storageSuffix}_${_code(native)}_${_code(learning)}';

  static String _code(String language) => language.trim().toLowerCase();

  /// The kept cards; null when there are none or the file cannot be read.
  static Future<List<Map<String, dynamic>>?> read({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
  }) =>
      ApiResponseCache.instance.getParsed(nameOf(kind, native, learning), userId,
          (json) => [for (final item in json['items'] as List<dynamic>) item as Map<String, dynamic>]);

  /// Replaces the kept cards. Never throws.
  static Future<void> write({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
    required List<Map<String, dynamic>> items,
    DateTime? now,
  }) =>
      ApiResponseCache.instance.set(nameOf(kind, native, learning), userId, {
        'kind': kind.name,
        'lang_native': _code(native),
        'lang_learning': _code(learning),
        'fetched_at': (now ?? DateTime.now()).toIso8601String(),
        'total': items.length,
        'items': items,
      });

  /// When the kept cards were fetched; a card changed since does not count. Null when there are none.
  static Future<DateTime?> fetchedAt({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
  }) =>
      ApiResponseCache.instance.getParsed(
          nameOf(kind, native, learning), userId, (json) => DateTime.parse(json['fetched_at'] as String));
}
