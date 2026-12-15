part of 'app_home.dart';

/// First-run tour after the language step: the learning-language flag at the
/// top, then the four tabs, each opened behind the scrim as it is explained.
/// Shown once per user on this device ([AppTourStore]).
extension _AppHomeTourCoordinator on _TalivoAppHomeState {
  void _scheduleAppTour(int userId) {
    Future<void>.delayed(const Duration(milliseconds: 700), () async {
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
    final messages = <String>[l10n.appTourIntro];
    void add(GlobalKey key, String message) {
      if (key.currentContext == null) return;
      keys.add(key);
      messages.add(message);
    }

    add(_tourLanguageKey, l10n.appTourLanguage);
    add(_tourTabKeys[AppHomeTabIndex.cards], l10n.appTourCards);
    add(_tourTabKeys[AppHomeTabIndex.learn], l10n.appTourLearn);
    add(_tourTabKeys[AppHomeTabIndex.guide], l10n.appTourCourse);
    add(_tourTabKeys[AppHomeTabIndex.profile], l10n.appTourProfile);
    return TutorialStepConfig(
      messages: messages,
      keys: keys,
      inflates: [for (final key in keys) key == _tourLanguageKey ? 4.0 : 0.0],
    );
  }

  void _showAppTourStep() {
    if (!mounted) return;
    final config = _appTourConfig();
    if (config.keys.isEmpty) return _endAppTour();
    _tourStep = _tourStep.clamp(0, config.stepCount - 1);
    final highlight = _tourStep - 1;
    if (highlight >= 0) {
      final tab = _tourTabKeys.indexOf(config.keys[highlight]);
      if (tab >= 0 && tab != _currentIndex) {
        _mutateHomeState(() {
          _currentIndex = tab;
          _navPulseTicks[tab]++;
        });
      }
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

  /// Ends on Learn, where a new learner starts.
  void _endAppTour() {
    _removeAppTourOverlay();
    if (!mounted || _currentIndex == AppHomeTabIndex.learn) return;
    _mutateHomeState(() {
      _currentIndex = AppHomeTabIndex.learn;
      _navPulseTicks[AppHomeTabIndex.learn]++;
    });
  }
}
