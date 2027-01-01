import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// The bodies of Rules cards (text, examples and the question they ask next) kept on the device,
/// per user and language pair, as the API sent them: `{'written_at': iso, 'cards': {id: json}}`.
/// The board says which cards a lesson takes and how far each is learned; a body only what it shows.
class TheoryCardStore {
  TheoryCardStore._();

  static String _name(String native, String learning) =>
      'course_cards_${native.trim().toLowerCase()}_${learning.trim().toLowerCase()}';

  /// The kept cards by id; empty when there are none or the file cannot be read. A card that cannot
  /// be read is left out.
  static Future<Map<int, TheoryCard>> read({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async =>
      await ApiResponseCache.instance.getParsed(_name(nativeLanguage, learningLanguage), userId, (json) {
        return {
          for (final entry in (json['cards'] as Map<String, dynamic>).entries)
            if ((int.tryParse(entry.key), _card(entry.value)) case (final id?, final card?)) id: card,
        };
      }) ??
      const {};

  static TheoryCard? _card(Object? json) {
    try {
      return TheoryCard.fromJson(json as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Adds or replaces [cards]; with [only] the cards not in it are dropped. [all] when every kept
  /// card was just fetched ([writtenAt]). Never throws.
  static Future<void> put({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    required List<Map<String, dynamic>> cards,
    Set<int>? only,
    bool all = false,
  }) =>
      ApiResponseCache.instance.patch(_name(nativeLanguage, learningLanguage), userId, (json) {
        final old = json['cards'];
        final kept = {
          if (old is Map<String, dynamic>) ...old,
          for (final card in cards)
            if (card['id'] is int) '${card['id']}': card,
        };
        if (only != null) kept.removeWhere((id, _) => !only.contains(int.tryParse(id)));
        json['cards'] = kept;
        if (all || json['written_at'] is! String) json['written_at'] = DateTime.now().toIso8601String();
      }, orElse: () => {});

  /// The kept cards count as fetched long ago ([writtenAt]), until they are all fetched again. Never
  /// throws.
  static Future<void> markOld({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.patch(_name(nativeLanguage, learningLanguage), userId,
          (json) => json['written_at'] = DateTime.fromMillisecondsSinceEpoch(0).toIso8601String());

  /// Removes the kept cards. Never throws.
  static Future<void> remove({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.remove(_name(nativeLanguage, learningLanguage), userId);

  /// When the kept cards were last all fetched (at first: when the first were kept). Cards added
  /// or replaced since do not count, or the others would never be fetched again. Null when there are none.
  static Future<DateTime?> writtenAt({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.getParsed(
          _name(nativeLanguage, learningLanguage), userId, (json) => DateTime.parse(json['written_at'] as String));
}
