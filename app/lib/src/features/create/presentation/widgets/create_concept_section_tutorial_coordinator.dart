part of 'create_concept_section.dart';

extension _CreateConceptSectionTutorialCoordinator on _CreateConceptSectionState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startCreateTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final l10n = AppLocalizations.of(context)!;
    final config = TutorialStepConfig(
      messages: [
        l10n.createTutorialIntro,
        l10n.createTutorialImage,
        l10n.createTutorialCaption,
        l10n.createTutorialTopics,
        l10n.createTutorialButton,
      ],
      keys: [
        _tutorialImageKey,
        _tutorialCaptionKey,
        _tutorialTopicsKey,
        _tutorialCreateButtonKey,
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
        _mutateCreateSectionState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }
}
