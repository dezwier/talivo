part of 'dictionary_screen.dart';

/// Tutorial-overlay sequencing for [DictionaryScreenState].
///
/// Kept as a `part` so the State class stays focused on data wiring while
/// preserving access to its private overlay state.
extension _DictionaryScreenTutorial on DictionaryScreenState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startDictionaryTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  TutorialStepConfig _buildTutorialSteps() {
    // Built fresh each time so we reflect current state (e.g. FABs visible).
    // Inflate amounts: smaller for FABs (0) so highlight is tight; 8 for card areas.
    final l10n = AppLocalizations.of(context)!;
    final hasCards = _controller.filteredItems.isNotEmpty;
    final keys = <GlobalKey>[];
    final messages = <String>[
      l10n.dictionaryTutorialIntro,
    ];
    final inflates = <double>[];
    if (hasCards) {
      keys.addAll([_tutorialConceptInfoKey, _tutorialLemmasKey]);
      messages.addAll([
        l10n.dictionaryTutorialImageCaption,
        l10n.dictionaryTutorialGenerated,
      ]);
      inflates.addAll([8.0, 8.0]);
    }
    keys.add(_filterButtonKey);
    messages.add(l10n.dictionaryTutorialFilter);
    inflates.add(0.0);
    return TutorialStepConfig(
        messages: messages, keys: keys, inflates: inflates);
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final config = _buildTutorialSteps();
    if (config.messages.isEmpty) return;
    final step = _tutorialStep.clamp(0, config.stepCount - 1);
    _tutorialStep = step;
    if (step >= config.stepCount) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: step,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _updateDictionaryScreenState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }
}
