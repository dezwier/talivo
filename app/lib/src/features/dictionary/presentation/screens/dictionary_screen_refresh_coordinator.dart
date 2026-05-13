part of 'dictionary_screen.dart';

extension _DictionaryScreenRefreshCoordinator on DictionaryScreenState {
  void _resetInitialLoadAfterAuthBoundary() {
    _hasPerformedInitialLoad = false;
    _initialLoadCompleted = false;
    _languageSwitchCoordinator.beginSwitch();
    _isLanguageSwitchInProgress = false;
    _suppressGenerateFabDuringSwitch = false;
    _frozenLanguageSwitchItems = null;
    _frozenLanguagesToShow = null;
    _frozenLanguageVisibility = null;
    _frozenSourceLanguageCode = null;
    _frozenTargetLanguageCode = null;
    _frozenEffectiveLearningScriptCodes = null;
    final countNotifier = widget.filteredCardCountNotifier;
    if (countNotifier != null) {
      countNotifier.value = null;
    }
  }

  void _onControllerChanged() {
    if (!_initialLoadCompleted) {
      _dataHelper.handleControllerChanged(_allLanguages, _needsResetOnLogin);
      if (_needsResetOnLogin) {
        _needsResetOnLogin = false;
      }
    }
    unawaited(
      FilterSheetResourceCache.instance.prefetchLanguageScripts(
        _controller.targetLanguageCode,
      ),
    );
    final nativeCode = Provider.of<AuthProvider>(context, listen: false)
        .currentUser
        ?.langNative;
    unawaited(
        FilterSheetResourceCache.instance.prefetchLanguageScripts(nativeCode));
    _syncFilteredCardCountNotifier();
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    if (!_initialLoadCompleted) return;
    // Keep the current dictionary list stable; avoid background reload storms.
  }
}
