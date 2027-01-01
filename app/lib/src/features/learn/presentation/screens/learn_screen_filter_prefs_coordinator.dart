part of 'learn_screen.dart';

extension _LearnScreenStateFilterPrefsCoordinator on LearnScreenState {
  String? _prefsSessionKey() {
    final u = _controller.currentUser?.id;
    final lang = _controller.learningLanguage;
    if (u == null || lang == null || lang.isEmpty) return null;
    return '$u|$lang';
  }

  Set<String>? _scriptCodesForPrefsClamp() {
    final codes = _learningScriptOptions
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    if (codes.length < 2) return null;
    return codes;
  }

  /// Restores Learn filter sheet prefs from local storage for the current user and learning language.
  Future<void> _ensureLearnFilterSheetPrefsApplied({
    Set<String>? validScriptCodes,
  }) async {
    final sessionKey = _prefsSessionKey();
    if (sessionKey == null) return;
    if (_topicFilterPrefsAppliedKey == sessionKey) return;

    final topics = _topics;
    final allTopicIds = topics.map((t) => t.id).toSet();
    // No deck of this kind yet: the first one to come still starts the filter.
    if (allTopicIds.isEmpty) return;

    final user = _controller.currentUser;
    final lang = _controller.learningLanguage;
    if (user == null || lang == null || lang.isEmpty) return;

    final prefs = await _learnFilterSheetPrefsStore.load(user.id, lang);
    if (!mounted) return;
    if (_prefsSessionKey() != sessionKey) return;

    if (prefs == null) {
      // A language not learned before on this device starts on A1.1 only.
      _controller.batchUpdateFilters(topicIds: starterTopicIds(topics, allTopicIds, widget.kind));
      _topicFilterPrefsAppliedKey = sessionKey;
      if (mounted) _mutateState(() {});
      return;
    }

    // A saved subset without decks is valid (no-topic-only filter). When none of its decks is
    // here any more (saved before Phrases, on sentence decks only), every deck is on.
    final subset = prefs.topicIds.intersection(allTopicIds);
    final topicIdsToApply = prefs.topicMode == ConceptTopicFilterMode.all ||
            (subset.isEmpty && prefs.topicIds.isNotEmpty)
        ? allTopicIds
        : subset;

    var scriptCodes = Set<String>.from(prefs.learningScriptCodes);
    if (validScriptCodes != null && validScriptCodes.isNotEmpty) {
      if (scriptCodes.isNotEmpty) {
        scriptCodes = scriptCodes.intersection(validScriptCodes);
      }
    } else if (_learningScriptOptions.length == 1) {
      // Single-script language: do not filter by script (see Italian / untagged lemmas).
      scriptCodes = {};
    }
    // When validScriptCodes is null because script metadata is not loaded yet
    // (_learningScriptOptions.isEmpty), keep [scriptCodes] from prefs; [_clampLearningScriptCodesAfterScriptsLoaded] runs after load.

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
      wordTypes: prefs.wordTypes,
      learningScriptCodes: scriptCodes,
    );
    _topicFilterPrefsAppliedKey = sessionKey;
    if (mounted) _mutateState(() {});
  }

  Future<void> _clampLearningScriptCodesAfterScriptsLoaded() async {
    final key = _prefsSessionKey();
    if (key == null || _topicFilterPrefsAppliedKey != key) return;
    // Not loaded, and none kept: that says nothing about the chosen script.
    if (_learningScriptOptions.isEmpty) return;
    if (_learningScriptOptions.length < 2) {
      final cur = _controller.selectedLearningScriptCodes;
      if (cur.isNotEmpty) {
        _controller.batchUpdateFilters(learningScriptCodes: <String>{});
        if (mounted && _controller.currentUser != null) {
          await _afterShellSharedFilterApplyLearn();
        }
      }
      return;
    }
    final allowed = _scriptCodesForPrefsClamp();
    if (allowed == null || allowed.isEmpty) return;
    final cur = _controller.selectedLearningScriptCodes;
    if (cur.isEmpty) return;
    final next = cur.intersection(allowed);
    if (next.length == cur.length) return;
    _controller.batchUpdateFilters(
      learningScriptCodes: next.isEmpty ? <String>{} : next,
    );
    if (mounted && _controller.currentUser != null) {
      await _afterShellSharedFilterApplyLearn();
    }
  }
}
