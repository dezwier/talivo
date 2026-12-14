part of 'dictionary_item.dart';

extension _DictionaryItemStateGrammar on _DictionaryItemWidgetState {
  void _onOptimisticGrammarBreakdownGenerated(
    int lemmaId,
    GrammarBreakdownResult result,
  ) {
    _mutateDictionaryItemState(() {
      _optimisticLearningGrammarBreakdown = result;
      _optimisticLearningGrammarLemmaId = lemmaId;
      _asymCardExpanded = false;
    });
  }

  /// The optimistic breakdown, when it was made for [lemmaId]: an answer for another lemma of
  /// this concept (the learning language changed, or it arrived late) is not this card's.
  GrammarBreakdownResult? _optimisticGrammarBreakdownFor(int? lemmaId) {
    if (lemmaId == null || lemmaId != _optimisticLearningGrammarLemmaId) {
      return null;
    }
    return _optimisticLearningGrammarBreakdown;
  }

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

  String _missingLemmaStateKey({
    required int conceptId,
    required String languageCode,
  }) {
    return '${conceptId}_${languageCode.toLowerCase()}';
  }

  void _setMissingLemmaGeneration(
    String stateKey, {
    required bool isGenerating,
  }) {
    _mutateDictionaryItemState(() {
      if (isGenerating) {
        _generatingMissingLemmaKeys.add(stateKey);
      } else {
        _generatingMissingLemmaKeys.remove(stateKey);
      }
    });
  }

  void _markAwaitingAutoGrammarForConcept(int conceptId) {
    if (!mounted) return;
    _mutateDictionaryItemState(() => _awaitingAutoGrammarConceptIds.add(conceptId));
    Future<void>.delayed(const Duration(seconds: 12), () {
      if (!mounted) return;
      if (_awaitingAutoGrammarConceptIds.contains(conceptId)) {
        _mutateDictionaryItemState(
            () => _awaitingAutoGrammarConceptIds.remove(conceptId));
      }
    });
  }

  bool _isAwaitingAutoGrammarForConcept(int conceptId) =>
      _awaitingAutoGrammarConceptIds.contains(conceptId);

  double _badgeOpacityFromConfidence(double confidenceScore) {
    final clamped = confidenceScore.clamp(0.0, 1.0);
    return 0.12 + (clamped * 0.06);
  }

  String _badgeTitleWithEllipsis(String title) {
    final trimmed = title.trim();
    if (trimmed.length <= 50) return trimmed;
    return '${trimmed.substring(0, 50)}...';
  }

  Widget _buildGrammarTagsRow(
    BuildContext context, {
    required List<DictionaryCardGrammarTag> grammarTags,
    required String learningLanguageCode,
  }) {
    final sortedTags = grammarTagsSortedForDisplay(grammarTags);
    return DictionaryItemFadingTagsRow(
      sortedTags: sortedTags,
      learningLanguageCode: learningLanguageCode,
      badgeOpacityFromConfidence: _badgeOpacityFromConfidence,
      badgeTitleWithEllipsis: _badgeTitleWithEllipsis,
    );
  }
}
