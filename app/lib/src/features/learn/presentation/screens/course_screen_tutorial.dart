part of 'course_screen.dart';

extension _CourseBodyTutorial on _CourseBodyState {
  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startCourseTutorial() {
    _tutorialStep = 0;
    if (widget.scrollController.hasClients) {
      widget.scrollController.jumpTo(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showTutorialStep();
    });
  }

  TutorialStepConfig _buildTutorialSteps({
    required bool showNext,
    required bool showPractice,
    required bool showPath,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final keys = <GlobalKey>[];
    final messages = <String>[l10n.courseTutorialIntro];
    void add(GlobalKey key, String message) {
      keys.add(key);
      messages.add(message);
    }

    if (showNext) add(_tutorialNextKey, l10n.courseTutorialNextStep);
    if (showPractice) add(_tutorialPracticeKey, l10n.courseTutorialPractice);
    add(_tutorialCatalogKey, l10n.courseTutorialCatalog);
    add(_tutorialFavoritesKey, l10n.courseTutorialFavorites);
    if (showPath) add(_tutorialPathKey, l10n.courseTutorialPath);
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
        _tutorialStep = newStep;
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
      showNext: _tutorialNextKey.currentContext != null,
      showPractice: _tutorialPracticeKey.currentContext != null,
      showPath: _tutorialPathKey.currentContext != null,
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
