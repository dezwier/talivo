part of 'dictionary_screen.dart';

/// Cards-hub filter / flashcard-mode preferences for [DictionaryScreenState].
///
/// Persists the cards-tab filter sheet snapshot and the flashcard testing toggle
/// per user and learning language.
extension _DictionaryScreenCardsPrefs on DictionaryScreenState {
  String? _cardsPrefsSessionKey() {
    final u = _controller.currentUser?.id;
    final lang = _controller.targetLanguageCode?.trim();
    if (u == null || lang == null || lang.isEmpty) return null;
    return '$u|$lang';
  }

  Future<void> _persistCardsFilterPrefs() async {
    final user = _controller.currentUser;
    final lang = _controller.targetLanguageCode?.trim();
    final topics = _allTopics;
    if (user == null || lang == null || lang.isEmpty || topics.isEmpty) {
      return;
    }
    final allAvailableTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
      topics,
      userId: user.id,
    );
    if (allAvailableTopicIds.isEmpty) return;
    final snapshot = ConceptFilterSheetPrefs.snapshot(
      selectedTopicIds: Set<int>.from(_controller.selectedTopicIds),
      allAvailableTopicIds: allAvailableTopicIds,
      includeWithoutTopic: _controller.showLemmasWithoutTopic,
      hasImages: _controller.hasImages,
      hasNoImages: _controller.hasNoImages,
      hasAudio: _controller.hasAudio,
      hasNoAudio: _controller.hasNoAudio,
      isComplete: _controller.isComplete,
      isIncomplete: _controller.isIncomplete,
      leitnerBins: _controller.selectedLeitnerBins,
      learningStatus: _controller.selectedLearningStatus,
      cardKinds: _controller.selectedCardKinds,
      wordTypes: _controller.selectedWordTypes,
      learningScriptCodes: _controller.selectedLearningScriptCodes,
    );
    await _cardsFilterPrefsStore.save(
      userId: user.id,
      learningLanguageCode: lang,
      prefs: snapshot,
    );
  }

  /// Saves an automatic filter adjustment, but not before this account's
  /// saved filter for the language was applied: a sign-in's topics arriving
  /// must not overwrite it with what was on screen before.
  Future<void> _persistCardsFilterPrefsOnceApplied() async {
    final sessionKey = _cardsPrefsSessionKey();
    if (sessionKey == null || _cardsFilterPrefsAppliedKey != sessionKey) return;
    await _persistCardsFilterPrefs();
  }

  Future<void> _ensureCardsFilterSheetPrefsApplied() async {
    if (widget.topicId != null) return;
    final sessionKey = _cardsPrefsSessionKey();
    if (sessionKey == null) return;
    if (_cardsFilterPrefsAppliedKey == sessionKey) return;
    final allTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
      _allTopics,
      userId: _controller.currentUser?.id,
    );
    if (allTopicIds.isEmpty) return;

    final user = _controller.currentUser;
    final lang = _controller.targetLanguageCode?.trim();
    if (user == null || lang == null || lang.isEmpty) return;

    final prefs = await _cardsFilterPrefsStore.load(user.id, lang);
    if (!mounted) return;
    if (_cardsPrefsSessionKey() != sessionKey) return;

    if (prefs == null) {
      // A language not learned before on this device starts on A1.1 only.
      _controller.batchUpdateFilters(topicIds: starterTopicIds(_allTopics, allTopicIds));
      _cardsFilterPrefsAppliedKey = sessionKey;
      _updateDictionaryScreenState(() {});
      return;
    }

    final topicIdsToApply = prefs.topicMode == ConceptTopicFilterMode.all
        ? allTopicIds
        : prefs.topicIds.intersection(allTopicIds); // an empty subset is valid (no-topic-only filter)

    _controller.batchUpdateFilters(
      topicIds: topicIdsToApply,
      showLemmasWithoutTopic: prefs.includeWithoutTopic,
      hasImages: prefs.hasImages,
      hasNoImages: prefs.hasNoImages,
      hasAudio: prefs.hasAudio,
      hasNoAudio: prefs.hasNoAudio,
      isComplete: prefs.isComplete,
      isIncomplete: prefs.isIncomplete,
      leitnerBins: prefs.leitnerBins,
      learningStatus: prefs.learningStatus,
      cardKinds: Set<String>.from(prefs.cardKinds),
      wordTypes: Set<String>.from(prefs.wordTypes),
      learningScriptCodes: Set<String>.from(prefs.learningScriptCodes),
    );
    _cardsFilterPrefsAppliedKey = sessionKey;
    _updateDictionaryScreenState(() {});
  }

  Future<void> _reloadCardsFlashcardTestingPref() async {
    if (!widget.compactHubLayout) return;
    final auth = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final v = await _cardsFlashcardPrefsStore.loadTestingMode(
      userId: auth?.id,
      learningLanguageCode: auth?.langLearning,
    );
    if (!mounted) return;
    if (v != _cardsTestingLayout) {
      _updateDictionaryScreenState(() => _cardsTestingLayout = v);
    }
  }

  Future<void> _toggleCardsFlashcardTestingMode() async {
    final auth = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final uid = auth?.id;
    final langLearning = auth?.langLearning?.trim();
    if (uid == null || langLearning == null || langLearning.isEmpty) return;
    final next = !_cardsTestingLayout;
    _updateDictionaryScreenState(() => _cardsTestingLayout = next);
    await _cardsFlashcardPrefsStore.saveTestingMode(
      userId: uid,
      learningLanguageCode: langLearning,
      testing: next,
    );
  }

  List<String> _orderedLanguagesForHubItem({
    required List<String> base,
    required bool testingMode,
    required String? sourceCode,
    required String? targetCode,
  }) {
    if (!testingMode) return base;
    final nn = sourceCode?.trim().toLowerCase();
    final nl = targetCode?.trim().toLowerCase();
    if (nn == null || nl == null || nn.isEmpty || nl.isEmpty || nn == nl) {
      return base;
    }
    String? nativeRaw;
    String? learnRaw;
    for (final entry in base) {
      final t = entry.trim().toLowerCase();
      if (t == nn) nativeRaw = entry.trim();
      if (t == nl) learnRaw = entry.trim();
    }
    if (nativeRaw == null || learnRaw == null) return base;
    return [learnRaw, nativeRaw];
  }
}
