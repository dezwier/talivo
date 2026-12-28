import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// A card of the user that the AI would put in the other subject, still to be answered.
class KindSuggestion {
  const KindSuggestion({
    required this.conceptId,
    required this.term,
    required this.kind,
    required this.suggestedKind,
  });

  final int conceptId;
  final String term;
  final CardKind kind;
  final CardKind suggestedKind;

  factory KindSuggestion.fromJson(Map<String, dynamic> json) => KindSuggestion(
        conceptId: json['concept_id'] as int,
        term: json['term'] as String,
        kind: CardKind.fromApi(json['kind'] as String?),
        suggestedKind: CardKind.fromApi(json['suggested_kind'] as String?),
      );
}
