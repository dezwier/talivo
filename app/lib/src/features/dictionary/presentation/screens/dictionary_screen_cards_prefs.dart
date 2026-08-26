part of 'dictionary_screen.dart';

/// Cards-hub filter / flashcard-mode preferences for [DictionaryScreenState].
///
/// Persists the cards-tab filter sheet snapshot and the flashcard testing toggle
/// per user and learning language, and renders the small in-screen toast that
/// confirms the toggle.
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
    if (widget.showTopicDeckStrip) {
      _constrainHubTopicFilter();
    }
    // Cards hub All is own/shared/followed decks only. Comparing against the
    // full provider list (including unfollowed catalogs) persisted All as a
    // subset, which later lit up every tile except All.
    final allAvailableTopicIds = widget.showTopicDeckStrip
        ? _hubTopicIds()
        : topics.map((t) => t.id).toSet();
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
      learningScriptCodes: _controller.selectedLearningScriptCodes,
    );
    await _cardsFilterPrefsStore.save(
      userId: user.id,
      learningLanguageCode: lang,
      prefs: snapshot,
    );
  }

  Future<void> _ensureCardsFilterSheetPrefsApplied() async {
    if (widget.topicId != null) return;
    final sessionKey = _cardsPrefsSessionKey();
    if (sessionKey == null) return;
    if (_cardsFilterPrefsAppliedKey == sessionKey) return;
    final allTopicIds = _allTopics.map((t) => t.id).toSet();
    if (allTopicIds.isEmpty) return;

    final user = _controller.currentUser;
    final lang = _controller.targetLanguageCode?.trim();
    if (user == null || lang == null || lang.isEmpty) return;

    final prefs = await _cardsFilterPrefsStore.load(user.id, lang);
    if (!mounted) return;
    if (_cardsPrefsSessionKey() != sessionKey) return;

    if (prefs == null) {
      _cardsFilterPrefsAppliedKey = sessionKey;
      _updateDictionaryScreenState(() {});
      return;
    }

    final Set<int> topicIdsToApply;
    if (prefs.topicMode == ConceptTopicFilterMode.all) {
      topicIdsToApply =
          widget.showTopicDeckStrip ? _hubTopicIds() : allTopicIds;
    } else {
      // Empty subset is valid (no-topic-only filter).
      topicIdsToApply = prefs.topicIds.intersection(allTopicIds);
    }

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
      learningScriptCodes: Set<String>.from(prefs.learningScriptCodes),
    );
    if (widget.showTopicDeckStrip) {
      _constrainHubTopicFilter();
    }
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

  void _showCardsModeFeedback(String message) {
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _cardsModeFeedbackEntry?.remove();
    _cardsModeFeedbackEntry = null;
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        kBottomNavigationBarHeight +
        42;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 16,
        right: 16,
        bottom: bottom,
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: theme.brightness == Brightness.dark
                    ? theme.colorScheme.inverseSurface
                    : theme.colorScheme.surface,
                border: Border.all(
                  color: theme.brightness == Brightness.dark
                      ? Colors.transparent
                      : theme.colorScheme.outline.withValues(alpha: 0.3),
                ),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.brightness == Brightness.dark
                      ? theme.colorScheme.onInverseSurface
                      : theme.colorScheme.onSurface,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _cardsModeFeedbackEntry = entry;
    overlay.insert(entry);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (_cardsModeFeedbackEntry == entry) {
        entry.remove();
        _cardsModeFeedbackEntry = null;
      }
    });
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
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final feedbackMessage = next
        ? l10n.dictionaryCardsFabTestingMode
        : l10n.dictionaryCardsFabLearningMode;
    _showCardsModeFeedback(feedbackMessage);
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
