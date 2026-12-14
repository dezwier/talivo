part of 'dictionary_item.dart';

extension _DictionaryItemFaceLanguage on _DictionaryItemWidgetState {
  String? _resolveFaceLanguageCode({required bool isFront}) {
    // Front/back must follow visibility selection order exactly.
    // Selection order convention:
    // - first selected language -> back
    // - second selected language -> front
    //
    // This keeps the default startup behavior (native first, learning second)
    // as native-on-back and learning-on-front, while allowing any two chosen
    // languages to drive face rendering without native/learning overrides.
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

  /// Learning-lemma breakdown on the explanation back (hub Cards learning stack).
  Widget _hubLearningLemmaGrammarSection(BuildContext context) {
    return Builder(
      builder: (context) {
        final user = context.read<AuthProvider?>()?.currentUser;
        final isMissingLemmaGeneratingForConcept = _generatingMissingLemmaKeys
            .any((key) => key.startsWith('${widget.item.conceptId}_'));
        final isAwaitingAutoGrammarForConcept =
            _isAwaitingAutoGrammarForConcept(widget.item.conceptId);
        final learningCard = widget.item.learningLemmaForGrammarBreakdown(
          userLangLearning: user?.langLearning,
          userLangNative: user?.langNative,
          targetLanguageCodeFallback: widget.targetLanguageCode,
        );
        return DictionaryBackGrammarSection(
          learningCard: learningCard,
          optimisticBreakdown: _optimisticGrammarBreakdownFor(learningCard?.id),
          isAwaitingGeneratedLemma: widget.isLemmaGenerationInProgress ||
              isMissingLemmaGeneratingForConcept ||
              isAwaitingAutoGrammarForConcept,
          onBreakdownGenerated: _onOptimisticGrammarBreakdownGenerated,
          onRefreshConcept: () async {
            final cb = widget.onRefreshConcept;
            if (cb != null) await cb(widget.item.conceptId);
          },
        );
      },
    );
  }
}
