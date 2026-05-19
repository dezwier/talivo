part of 'grammar_catalog_tab.dart';

/// Tutorial-overlay sequencing for [_GrammarCatalogTabState].
///
/// Kept as a `part` so the State class stays small while preserving access to
/// its private members.
extension _GrammarCatalogTabTutorial on _GrammarCatalogTabState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startGrammarTutorial() {
    void start() {
      if (!mounted) return;
      _tutorialStep = 0;
      _showGrammarTutorialStep();
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    final isBuildLocked = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (isBuildLocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => start());
      return;
    }
    start();
  }

  void _showGrammarTutorialStep() {
    if (!mounted) return;
    _removeTutorialOverlay();
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    const config = TutorialStepConfig(
      messages: const [
        'Explore the language features catalog, switch grouping (Category/CEFR), and tap a feature to read its article.'
      ],
      keys: const [],
    );

    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _tutorialStep = newStep;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showGrammarTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }
}
