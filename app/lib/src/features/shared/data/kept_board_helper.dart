import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/held_back.dart';

/// The maps in a JSON list; none when [value] is not one.
Iterable<Map<String, dynamic>> jsonMaps(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>() : const [];

/// Marks the board or pack kept as [name] with [heldBackKey]; nothing when there is none.
Future<void> holdBackKept(String name, int userId) =>
    ApiResponseCache.instance.patch(name, userId, (json) => json[heldBackKey] = true);

/// Writes a lesson the API does not have yet into the board kept as [name], so its cards are not
/// offered again: a card in [learned] is in the deck, in the first bin; one in [reviewed] is no
/// longer due. [cardsOf] finds the cards of the board, [idKey] names their id. No kept board:
/// nothing. Never throws.
Future<void> writeLessonIntoKeptBoard<K>(
  String name, {
  required int userId,
  required Iterable<Map<String, dynamic>> Function(Map<String, dynamic> board) cardsOf,
  required String idKey,
  required Set<K> learned,
  required Set<K> reviewed,
}) =>
    ApiResponseCache.instance.patch(name, userId, (board) {
      for (final card in cardsOf(board)) {
        final id = card[idKey];
        if (learned.contains(id)) {
          card
            ..['in_deck'] = true
            ..['leitner_bin'] = 1
            ..['due'] = false;
        }
        if (reviewed.contains(id)) card['due'] = false;
      }
    });
