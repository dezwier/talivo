part of 'dictionary_screen.dart';

extension _DictionaryScreenLanguageSwitch on DictionaryScreenState {
  /// Native + learning for dictionary requests / card faces.
  ///
  /// When the languages catalog is not loaded yet, still trust the profile codes
  /// so a learning-language change is never skipped (which left Cards on a stale
  /// language pair / disk cache).
  List<String> _buildVisibleCodesForUser(dynamic user) {
    return visibleLanguageCodesForProfile(
      langNative: user?.langNative as String?,
      langLearning: user?.langLearning as String?,
      catalogCodes: _allLanguages.map((language) => language.code).toSet(),
    );
  }

  /// Keeps language visibility locked to the user's current native/learning pair.
  /// Returns true when visibility (or controller visible codes) changed.
  bool _syncLanguageVisibilityToUser({bool forceReset = false}) {
    final user = _controller.currentUser;
    if (user == null) return false;
    final visibleCodes = _buildVisibleCodesForUser(user);
    if (visibleCodes.isEmpty) return false;

    final currentVisible = _languageVisibilityManager
        .getVisibleLanguageCodes()
        .map((c) => c.trim().toLowerCase())
        .where((c) => c.isNotEmpty)
        .toSet();
    final wanted = visibleCodes
        .map((c) => c.trim().toLowerCase())
        .where((c) => c.isNotEmpty)
        .toSet();
    final outOfSync = currentVisible.length != wanted.length ||
        !currentVisible.containsAll(wanted);

    if (!forceReset && !outOfSync) {
      final controllerVisible =
          _controller.visibleLanguageCodes.map((c) => c.toLowerCase()).toSet();
      if (controllerVisible.length == wanted.length &&
          controllerVisible.containsAll(wanted)) {
        return false;
      }
    }

    if (_allLanguages.isNotEmpty) {
      _languageVisibilityManager.initializeForLoggedInUser(
        _allLanguages,
        user.langNative,
        user.langLearning,
        forceReset: true,
      );
    }
    // Do not wrap in begin/endInitialization: callers that need a silent
    // update (startup) already hold the init lock; otherwise visibility
    // changes must trigger a dictionary reload.
    _controller.setVisibleLanguageCodes(visibleCodes);
    _controller.setLanguageCodes(visibleCodes, triggerSearchReload: false);
    return true;
  }

  void _beginLanguageSwitchUiFreeze({
    required String? frozenSourceCode,
    required String? frozenTargetCode,
  }) {
    _clearUiDismissedConceptIds();
    _updateDictionaryScreenState(() {
      _isLanguageSwitchInProgress = true;
      _suppressGenerateFabDuringSwitch = true;
      _frozenLanguageSwitchItems =
          List<PairedDictionaryItem>.from(_controller.filteredItems);
      _frozenLanguagesToShow =
          List<String>.from(_languageVisibilityManager.languagesToShow);
      _frozenLanguageVisibility =
          Map<String, bool>.from(_languageVisibilityManager.languageVisibility);
      _frozenSourceLanguageCode =
          (frozenSourceCode != null && frozenSourceCode.isNotEmpty)
              ? frozenSourceCode
              : _controller.sourceLanguageCode;
      _frozenTargetLanguageCode =
          (frozenTargetCode != null && frozenTargetCode.isNotEmpty)
              ? frozenTargetCode
              : _controller.targetLanguageCode;
      _frozenEffectiveLearningScriptCodes =
          _controller.getEffectiveLearningScriptCodes() == null
              ? null
              : List<String>.from(
                  _controller.getEffectiveLearningScriptCodes()!,
                );
    });
    _refreshFabOpacity();
  }

  Future<void> _runAtomicLanguageSwitch({
    required int switchToken,
    required String? sourceCode,
    required String? targetCode,
    required List<String> visibleCodes,
  }) async {
    if (!mounted) return;
    try {
      _controller.beginInitialization();
      if (_allLanguages.isNotEmpty) {
        _languageVisibilityManager.initializeForLoggedInUser(
          _allLanguages,
          sourceCode,
          targetCode,
          forceReset: true,
        );
      }
      _dataHelper.syncTopicsForLanguageSwitch();
      if (widget.topicId == null) {
        await _ensureCardsFilterSheetPrefsApplied();
      }
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }

      _controller.batchUpdateFilters(learningScriptCodes: <String>{});
      _controller.setVisibleLanguageCodes(visibleCodes);
      _controller.setLanguageCodes(
        visibleCodes,
        triggerSearchReload: false,
      );
      _controller.endInitialization();

      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }
      // Cache-first: unfreeze as soon as pair cache (or network page) is ready;
      // concept-count stays off this critical path.
      await _controller.loadForLanguageSwitch();
    } finally {
      if (mounted && _languageSwitchCoordinator.isCurrent(switchToken)) {
        _updateDictionaryScreenState(() {
          _isLanguageSwitchInProgress = false;
          _frozenLanguageSwitchItems = null;
          _frozenLanguagesToShow = null;
          _frozenLanguageVisibility = null;
          _frozenSourceLanguageCode = null;
          _frozenTargetLanguageCode = null;
          _frozenEffectiveLearningScriptCodes = null;
        });
        unawaited(_reloadCardsFlashcardTestingPref());
        unawaited(_releaseGenerateFabSuppression(switchToken));
      }
    }
  }

  Future<void> _releaseGenerateFabSuppression(int switchToken) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
    _updateDictionaryScreenState(
      () => _suppressGenerateFabDuringSwitch = false,
    );
    _refreshFabOpacity();
  }
}
