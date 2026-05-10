part of 'app_home.dart';

extension _AppHomeGrammarCatalogCoordinator on _TalivoAppHomeState {
  void _cancelGrammarCatalogAvailability() {
    final hadWork = _grammarCatalogRequestedLearning != null ||
        _grammarCatalogHasFeatures != false;
    _grammarCatalogAvailabilitySeq++;
    _grammarCatalogRequestedLearning = null;
    _grammarCatalogRequestedNative = null;
    if (!hadWork) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _closeGrammarEndDrawerIfOpen();
      _mutateHomeState(() => _grammarCatalogHasFeatures = false);
    });
  }

  void _maybeSyncGrammarCatalogAvailability(String? learning, String? native) {
    if (learning == null ||
        learning.isEmpty ||
        native == null ||
        native.isEmpty) {
      _cancelGrammarCatalogAvailability();
      return;
    }
    if (_grammarCatalogRequestedLearning == learning &&
        _grammarCatalogRequestedNative == native) {
      return;
    }
    _grammarCatalogRequestedLearning = learning;
    _grammarCatalogRequestedNative = native;
    _grammarCatalogAvailabilitySeq++;
    final seq = _grammarCatalogAvailabilitySeq;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
      _closeGrammarEndDrawerIfOpen();
      _mutateHomeState(() => _grammarCatalogHasFeatures = null);
      try {
        final features = await GrammarCatalogService.getFeatures(
          learningLanguageCode: learning,
          nativeLanguageCode: native,
        );
        if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
        if (features.isEmpty) {
          _closeGrammarEndDrawerIfOpen();
        }
        _mutateHomeState(() => _grammarCatalogHasFeatures = features.isNotEmpty);
      } catch (_) {
        if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
        _closeGrammarEndDrawerIfOpen();
        _mutateHomeState(() => _grammarCatalogHasFeatures = false);
      }
    });
  }
}
