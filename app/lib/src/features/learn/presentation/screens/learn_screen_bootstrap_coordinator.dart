part of 'learn_screen.dart';

extension _LearnScreenStateBootstrapCoordinator on _LearnScreenState {
  /// Call when Learn shell is present so splash can dismiss.
  /// We intentionally do not wait for full lesson/Leitner network load.
  void _maybeSignalInitialPageReady() {
    if (_hasSignalledSplashReady || !mounted) return;
    if (!widget.isCurrentTab || _controller.currentUser == null) return;
    _hasSignalledSplashReady = true;
    Provider.of<SplashHoldProvider>(context, listen: false)
        .setInitialPageReady(true);
  }

  void _initializeController() {
    if (_isInitializingController) return;
    _isInitializingController = true;

    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    final shouldLoadLeitner =
        user != null && learningLanguage != null && learningLanguage.isNotEmpty;
    if (shouldLoadLeitner && mounted && widget.isCurrentTab) {
      _mutateState(() {
        _isLoadingLeitner = true;
      });
      _loadLeitnerDistribution();
    }
    _controller.initialize().whenComplete(() {
      unawaited(_loadLearningScriptsForFilter());
      unawaited(_controller.prefetchWorkoutsForModes(
        cardModes: const ['learned', 'new', 'practice'],
      ));
      if (mounted) {
        _mutateState(() {
          _isInitializingController = false;
        });
        _maybeSignalInitialPageReady();
      }
    });
  }
}
