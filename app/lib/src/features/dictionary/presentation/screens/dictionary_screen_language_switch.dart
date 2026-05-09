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

  Future<void> _runAtomicLanguageSwitch({
    required int switchToken,
    required String? frozenSourceCode,
    required String? frozenTargetCode,
    required String? sourceCode,
    required String? targetCode,
    required List<String> visibleCodes,
  }) async {
    if (!mounted) return;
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
    try {
      await _controller.applyLanguageSwitchAndRefresh(
        visibleLanguageCodes: visibleCodes,
      );
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      _controller.beginInitialization();
      _dataHelper.loadTopics();
      await _waitForNextFrame();
      await _waitForNextFrame();
      if (widget.topicId == null) {
        await _ensureCardsFilterSheetPrefsApplied();
      }
      _controller.endInitialization();
      await _controller.refresh();
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      _languageVisibilityManager.initializeForLoggedInUser(
        _allLanguages,
        sourceCode,
        targetCode,
        forceReset: true,
      );
    } finally {
      _controller.endInitialization();
      if (mounted && switchToken == _activeLanguageSwitchToken) {
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        _previousTopicIds =
            topicsProvider.topics.map((t) => t.id).toSet();
        _updateDictionaryScreenState(() {
          _isLanguageSwitchInProgress = false;
          _frozenLanguageSwitchItems = null;
          _frozenLanguagesToShow = null;
          _frozenLanguageVisibility = null;
          _frozenSourceLanguageCode = null;
          _frozenTargetLanguageCode = null;
          _frozenEffectiveLearningScriptCodes = null;
        });
        unawaited(_releaseGenerateFabSuppression(switchToken));
      }
    }
  }

  Future<void> _releaseGenerateFabSuppression(int switchToken) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || switchToken != _activeLanguageSwitchToken) return;
    _updateDictionaryScreenState(
      () => _suppressGenerateFabDuringSwitch = false,
    );
  }

  Future<void> _waitForNextFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      completer.complete();
    });
    return completer.future;
  }
}
