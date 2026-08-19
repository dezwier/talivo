part of 'learn_micro_articles_section.dart';

extension _LearnMicroArticlesSectionTutorial
    on _LearnMicroArticlesSectionState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startGuideTutorial() {
    _tutorialStep = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showTutorialStep();
    });
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final hasCatalog = _features.isNotEmpty;
    final config = TutorialStepConfig(
      messages: [
        l10n.guideTutorialIntro,
        if (hasCatalog) l10n.guideTutorialPersonal,
        if (hasCatalog) l10n.guideTutorialCatalog,
      ],
      keys: [
        if (hasCatalog) _tutorialPersonalKey,
        if (hasCatalog) _tutorialCatalogKey,
      ],
    );
    if (_tutorialStep > 0 && _tutorialStep > config.keys.length) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _tutorialStep = newStep;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }
}
