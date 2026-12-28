part of 'app_home.dart';

/// First-run tour after the language step, in 4 steps: the welcome on the
/// learning-language flag (bottom left), the Cards tab, the Learn tab, and last
/// the Learn hub's Start learning card (the journey starts), where the tour ends.
/// Each tab opens behind the scrim as it is explained. Profile (and the
/// Vocabulary | Theory switch) are left for later. Shown once per user on this device ([AppTourStore]).
extension _AppHomeTourCoordinator on _TalivoAppHomeState {
  /// Starts once the Cards list has its cards (the picker has faded out and
  /// the new language's cards are in), not over them arriving.
  void _scheduleAppTour(int userId) {
    Future<void>.delayed(const Duration(milliseconds: 400), () async {
      await CardsListSettled.waitUntilSettled(CardKind.words);
      if (!mounted) return;
      final store = AppTourStore();
      if (await store.hasSeen(userId)) return;
      if (!mounted) return;
      if (context.read<AuthProvider>().currentUser?.id != userId) return;
      // Phones only: the wide layout has no bottom bar to point at.
      if (_tourTabKeys.any((key) => key.currentContext == null)) return;
      await store.markSeen(userId);
      if (!mounted) return;
      _tourStep = 0;
      _showAppTourStep();
    });
  }

  TutorialStepConfig _appTourConfig() {
    final l10n = AppLocalizations.of(context)!;
    final keys = <GlobalKey>[];
    final messages = <String>[];
    void add(GlobalKey key, String message) {
      if (key.currentContext == null) return;
      keys.add(key);
      messages.add(message);
    }

    // The welcome is the flag step's title; Cards stays behind it.
    add(_tourTabKeys[AppHomeBottomNav.languageItem], l10n.appTourLanguage);
    add(_tourTabKeys[AppHomeTabIndex.cards], l10n.appTourCards);
    add(_tourTabKeys[AppHomeTabIndex.learn], l10n.appTourLearn);
    add(
      LearnHubTourKeys.startLearning(CardKind.words),
      l10n.appTourStartLearning(LessonScenarioRegistry.newCards.cardsToLearn),
    );
    return TutorialStepConfig(
      messages: messages,
      keys: keys,
      inflates: [for (final _ in keys) 0.0],
      hasIntro: false,
    );
  }

  void _showAppTourStep() {
    if (!mounted) return;
    final config = _appTourConfig();
    if (config.keys.isEmpty) return _endAppTour();
    _tourStep = _tourStep.clamp(0, config.stepCount - 1);
    final key = config.keys[_tourStep];
    final tab = key == LearnHubTourKeys.startLearning(CardKind.words)
        ? AppHomeTabIndex.learn
        : _tourTabKeys.indexOf(key);
    // The language item is no tab: the screen behind it stays.
    if (tab >= 0 && tab < AppHomeTabIndex.count && tab != _currentIndex) {
      _mutateHomeState(() {
        _currentIndex = tab;
        _navPulseTicks[tab]++;
      });
    }
    _removeAppTourOverlay();
    _tourOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tourStep,
      config: config,
      onRemove: _endAppTour,
      onStepChanged: (step) {
        _tourStep = step;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showAppTourStep());
      },
    );
    Overlay.of(context).insert(_tourOverlayEntry!);
  }

  void _removeAppTourOverlay() {
    _tourOverlayEntry?.remove();
    _tourOverlayEntry = null;
  }

  /// Ends on Learn, at the Start learning button the last step pointed at.
  void _endAppTour() {
    _removeAppTourOverlay();
    if (!mounted || _currentIndex == AppHomeTabIndex.learn) return;
    _mutateHomeState(() {
      _currentIndex = AppHomeTabIndex.learn;
      _navPulseTicks[AppHomeTabIndex.learn]++;
    });
  }
}
