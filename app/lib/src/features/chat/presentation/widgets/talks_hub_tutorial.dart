part of 'talks_hub.dart';

extension _TalksHubTutorial on TalksHubState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startTalksTutorial() {
    if (_seeAll != _TalksSeeAll.none) {
      _closeSeeAll();
    }
    _tutorialStep = 0;
    if (_hubScroll.hasClients) {
      _hubScroll.jumpTo(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showTutorialStep();
    });
  }

  TutorialStepConfig _buildTutorialSteps({
    required bool showContinue,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final keys = <GlobalKey>[];
    final messages = <String>[l10n.talksTutorialIntro];
    void add(GlobalKey key, String message) {
      keys.add(key);
      messages.add(message);
    }

    add(_tutorialFreeTalkKey, l10n.talksTutorialFreeTalk);
    if (showContinue) {
      add(_tutorialContinueKey, l10n.talksTutorialContinue);
    }
    add(_tutorialRecommendedKey, l10n.talksTutorialRecommended);
    add(_tutorialArticlesKey, l10n.talksTutorialArticles);
    return TutorialStepConfig(messages: messages, keys: keys);
  }

  void _insertTutorialOverlay(TutorialStepConfig config) {
    _removeTutorialOverlay();
    if (config.messages.isEmpty) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _mutateHubState(() {
          _tutorialStep = newStep;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  Future<void> _ensureTutorialTargetVisible(GlobalKey key) async {
    final target = key.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 220),
      alignment: 0.12,
      curve: Curves.easeOutCubic,
    );
  }

  void _showTutorialStep() {
    final config = _buildTutorialSteps(
      showContinue: widget.conversations.isNotEmpty,
    );
    if (config.messages.isEmpty) return;
    _tutorialStep = _tutorialStep.clamp(0, config.stepCount - 1);
    _insertTutorialOverlay(config);

    final highlightIndex = config.hasIntro ? _tutorialStep - 1 : _tutorialStep;
    if (highlightIndex < 0 || highlightIndex >= config.keys.length) return;
    final key = config.keys[highlightIndex];
    final step = _tutorialStep;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _ensureTutorialTargetVisible(key);
      if (!mounted || _tutorialStep != step) return;
      _insertTutorialOverlay(config);
    });
  }
}
