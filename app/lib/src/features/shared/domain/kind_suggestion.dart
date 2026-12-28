import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_move_result.dart';

/// A deck a suggested card leaves when it is moved. No [name]: the user cannot see that deck.
class SuggestionDeck {
  const SuggestionDeck({required this.topicId, this.name});

  final int topicId;
  final String? name;

  factory SuggestionDeck.fromJson(Map<String, dynamic> json) =>
      SuggestionDeck(topicId: json['topic_id'] as int, name: json['name'] as String?);
}

/// A card of the user that the AI would put in the other subject, still to be answered.
class KindSuggestion {
  const KindSuggestion({
    required this.conceptId,
    required this.term,
    required this.kind,
    required this.suggestedKind,
    this.decks = const [],
  });

  final int conceptId;
  final String term;
  final CardKind kind;
  final CardKind suggestedKind;
  final List<SuggestionDeck> decks;

  factory KindSuggestion.fromJson(Map<String, dynamic> json) => KindSuggestion(
        conceptId: json['concept_id'] as int,
        term: json['term'] as String,
        kind: CardKind.fromApi(json['kind'] as String?),
        suggestedKind: CardKind.fromApi(json['suggested_kind'] as String?),
        decks: [
          for (final deck in json['decks'] as List<dynamic>? ?? const [])
            SuggestionDeck.fromJson(deck as Map<String, dynamic>),
        ],
      );
}

/// The decks that moving all of [suggestions] takes cards out of, with how many cards each, and
/// how many more decks the user cannot see.
({List<LeftDeck> decks, int hidden}) decksLeftBy(List<KindSuggestion> suggestions) {
  final cards = <int, int>{};
  final names = <int, String?>{};
  for (final deck in suggestions.expand((suggestion) => suggestion.decks)) {
    cards[deck.topicId] = (cards[deck.topicId] ?? 0) + 1;
    names[deck.topicId] = deck.name;
  }
  final decks = [
    for (final MapEntry(key: id, value: name) in names.entries)
      if (name != null) LeftDeck(topicId: id, name: name, cards: cards[id]!),
  ];
  return (decks: decks, hidden: names.length - decks.length);
}
