part of 'dictionary_item.dart';

extension _DictionaryItemStateGrammar on _DictionaryItemWidgetState {
  void _onOptimisticGrammarBreakdownGenerated(
    int lemmaId,
    GrammarBreakdownResult result,
  ) {
    _mutateDictionaryItemState(() {
      _optimisticLearningGrammarBreakdown = (lemmaId: lemmaId, result: result);
      _asymCardExpanded = false;
    });
  }

  /// Only for the lemma it was made for: not after the learning language changed.
  GrammarBreakdownResult? _optimisticGrammarBreakdownFor(int? lemmaId) =>
      _optimisticLearningGrammarBreakdown?.lemmaId == lemmaId
          ? _optimisticLearningGrammarBreakdown?.result
          : null;

  String _faceGrammarStateKey({
    required String faceIdentity,
    required String languageCode,
    required int cardId,
  }) {
    return '${faceIdentity}_${languageCode.toLowerCase()}_$cardId';
  }

  void _storeGrammarExpandedItems(
    String stateKey,
    List<GrammarBreakdownItem>? items,
  ) {
    final previous = _grammarExpandedByFaceKey[stateKey];
    final next = (items == null || items.isEmpty) ? null : items;
    final unchanged = next == null
        ? previous == null
        : previous != null && listEquals(previous, next);
    if (unchanged) return;
    _mutateDictionaryItemState(() {
      if (next == null) {
        _grammarExpandedByFaceKey.remove(stateKey);
      } else {
        _grammarExpandedByFaceKey[stateKey] = next;
      }
    });
  }
}
