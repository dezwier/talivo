import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// A deck that moved cards are taken out of.
class LeftDeck {
  const LeftDeck({required this.topicId, required this.name, required this.cards});

  final int topicId;
  final String name;
  final int cards;

  factory LeftDeck.fromJson(Map<String, dynamic> json) => LeftDeck(
        topicId: json['topic_id'] as int,
        name: json['name'] as String,
        cards: json['cards'] as int,
      );
}

/// What moving a card or a deck to [kind] does, or did.
class KindMoveResult {
  const KindMoveResult({
    required this.kind,
    this.movedCards = 0,
    this.droppedCards = 0,
    this.leftDecks = const [],
    this.hiddenLeftDecks = 0,
  });

  final CardKind kind;
  final int movedCards;

  /// Cards taken out of the moved deck instead of moved with it.
  final int droppedCards;
  final List<LeftDeck> leftDecks;

  /// How many more decks moved cards are taken out of that the user cannot see.
  final int hiddenLeftDecks;

  factory KindMoveResult.fromJson(Map<String, dynamic> json) => KindMoveResult(
        kind: CardKind.fromApi(json['kind'] as String?),
        movedCards: json['moved_cards'] as int? ?? 0,
        droppedCards: json['dropped_cards'] as int? ?? 0,
        leftDecks: [
          for (final deck in json['left_decks'] as List<dynamic>? ?? const [])
            LeftDeck.fromJson(deck as Map<String, dynamic>),
        ],
        hiddenLeftDecks: json['hidden_left_decks'] as int? ?? 0,
      );
}
