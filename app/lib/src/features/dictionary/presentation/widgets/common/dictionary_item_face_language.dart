part of 'dictionary_item.dart';

extension _DictionaryItemFaceLanguage on _DictionaryItemWidgetState {
  String? _resolveFaceLanguageCode({required bool isFront}) {
    // Front/back must follow visibility selection order exactly.
    // Selection order convention:
    // - first selected language -> back
    // - second selected language -> front
    //
    // The default (native first, learning second) puts native on the back and
    // learning on the front; any two chosen languages drive the faces alike.
    final orderedVisibleCodes = <String>[];
    for (final rawCode in widget.languagesToShow) {
      final normalized = rawCode.trim().toLowerCase();
      if (normalized.isEmpty || orderedVisibleCodes.contains(normalized)) {
        continue;
      }
      orderedVisibleCodes.add(normalized);
    }

    if (orderedVisibleCodes.isNotEmpty) {
      if (orderedVisibleCodes.length == 1) {
        return orderedVisibleCodes.first;
      }
      return isFront ? orderedVisibleCodes[1] : orderedVisibleCodes.first;
    }

    // Prefer profile native/learning over arbitrary lemma languages on the item
    // (mixed prior learning languages when visibility was empty).
    final target = (widget.targetLanguageCode ?? '').trim().toLowerCase();
    final source = (widget.sourceLanguageCode ?? '').trim().toLowerCase();
    if (isFront) {
      if (target.isNotEmpty) return target;
      if (source.isNotEmpty) return source;
    } else {
      if (source.isNotEmpty) return source;
      if (target.isNotEmpty) return target;
    }
    final cardCodes = widget.item.cards
        .map((card) => card.languageCode.trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (cardCodes.isEmpty) return null;
    return cardCodes.first;
  }

  /// The learning lemma whose breakdown the explanation back shows.
  DictionaryCard? _learningLemmaForBackGrammar() {
    final user = context.read<AuthProvider?>()?.currentUser;
    return widget.item.learningLemmaForGrammarBreakdown(
      userLangLearning: user?.langLearning,
      userLangNative: user?.langNative,
      targetLanguageCodeFallback: widget.targetLanguageCode,
    );
  }

  /// No breakdown of the learning lemma in the user's native language yet, and
  /// none on its way: the explanation back then shows the native lemma as the
  /// front shows the learning one.
  bool _explanationBackLacksBreakdown() {
    final learningCard = _learningLemmaForBackGrammar();
    final breakdown = _optimisticGrammarBreakdownFor(learningCard?.id) ??
        learningCard?.grammarBreakdown;
    if (breakdown != null && breakdown.breakdown.isNotEmpty) return false;
    return !widget.isLemmaGenerationInProgress;
  }

  /// Learning-lemma breakdown on the explanation back (hub Cards learning stack).
  Widget _hubLearningLemmaGrammarSection(BuildContext context) {
    final learningCard = _learningLemmaForBackGrammar();
    return DictionaryBackGrammarSection(
      learningCard: learningCard,
      optimisticBreakdown: _optimisticGrammarBreakdownFor(learningCard?.id),
      isAwaitingGeneratedLemma: widget.isLemmaGenerationInProgress,
      onBreakdownGenerated: _onOptimisticGrammarBreakdownGenerated,
    );
  }
}
