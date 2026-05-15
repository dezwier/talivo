part of 'dictionary_screen.dart';

extension _DictionaryScreenLanguageSwitch on DictionaryScreenState {
  List<String> _buildVisibleCodesForUser(dynamic user) {
    final validCodes = _allLanguages.map((language) => language.code).toSet();
    final result = <String>[];
    final sourceCode = user?.langNative;
    final targetCode = user?.langLearning;
    if (sourceCode != null &&
        sourceCode.isNotEmpty &&
        validCodes.contains(sourceCode)) {
      result.add(sourceCode);
    }
    if (targetCode != null &&
        targetCode.isNotEmpty &&
        targetCode != sourceCode &&
        validCodes.contains(targetCode)) {
      result.add(targetCode);
    }
    return result;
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
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;

      _controller.batchUpdateFilters(learningScriptCodes: <String>{});
      _controller.setVisibleLanguageCodes(visibleCodes);
      _controller.setLanguageCodes(
        visibleCodes,
        triggerSearchReload: false,
      );
      _controller.endInitialization();

      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
      await _controller.refresh();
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
  }
}
