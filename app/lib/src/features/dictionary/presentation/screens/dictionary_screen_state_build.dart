part of 'dictionary_screen.dart';

/// [DictionaryScreenState] build tree and per-row item construction.
extension _DictionaryScreenStateBuild on DictionaryScreenState {
  Widget buildDictionaryScreen(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    if (widget.isCurrentTab) {
      StartupTrace.mark('dictionary_tab_visible');
    }
    if ((widget.isCurrentTab || widget.forceInitialLoad) &&
        !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _performInitialLoad();
      });
      if (_controller.currentUser != null &&
          !widget.compactHubLayout &&
          !widget.deferConceptLoadUntilVisible) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
    }
    final processingStore = context.watch<CardProcessingStore>();
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _hubListSpacing]),
      builder: (context, _) {
        final isLoggedIn = _controller.currentUser != null;
        final mergedItems =
            isLoggedIn ? _mergedDisplayItems(processingStore) : null;
        // When logged out, show body immediately with dummy card (no loading).
        // When logged in, show empty/loading until OUR initial load has completed; never show items from any other load.
        if (isLoggedIn &&
            !_initialLoadCompleted &&
            !widget.compactHubLayout &&
            !widget.deferConceptLoadUntilVisible) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
        if (_controller.errorMessage != null) {
          final errorView = DictionaryErrorState(
            errorMessage: isOnline
                ? _controller.errorMessage!
                : l10n.offlinePlaceholderTitle,
            offlineDetailMessage:
                isOnline ? null : l10n.offlineReconnectAndRetry,
            onRetry: _controller.refresh,
            isOffline: !isOnline,
            retryLabel: l10n.commonRetry,
          );
          if (widget.compactHubLayout) {
            return errorView;
          }
          return Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  title: l10n.navDictionary,
                  description: l10n.dictionaryScreenDescription,
                  icon: Icons.book_rounded,
                ),
                Expanded(child: errorView),
              ],
            ),
          );
        }

        final compact = widget.compactHubLayout;
        if (widget.isCurrentTab &&
            !_controller.isLoading &&
            !_controller.isRefreshing &&
            _initialLoadCompleted &&
            _controller.errorMessage == null) {
          StartupTrace.mark('dictionary_first_interactive');
        }
        if (compact) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _syncFilteredCardCountNotifier();
              _updateCardsHubFabVisibility();
            }
          });
        }
        return DictionaryScreenBody(
          scrollController: _scrollController,
          scaffoldKey: _scaffoldKey,
          controller: _controller,
          languageVisibilityManager: _languageVisibilityManager,
          isLoadingExport: _isLoadingExport,
          filterButtonKey: _filterButtonKey,
          tutorialFirstCardKey: _tutorialFirstCardKey,
          tutorialConceptInfoKey: _tutorialConceptInfoKey,
          tutorialLemmasKey: _tutorialLemmasKey,
          tutorialExportKey: _tutorialExportKey,
          cardsSectionKey: compact ? _cardsSectionKey : null,
          phraseCountText: isLoggedIn ? _buildPhraseCountText() : '',
          isLoggedIn: isLoggedIn,
          onRefresh: _onDictionaryRefresh,
          onFilterPressed: isLoggedIn
              ? () {
                  _ensureConceptLoadStarted();
                  showFilteringMenu(context);
                }
              : null,
          onExportPressed: compact || !isLoggedIn || !isOnline
              ? null
              : () => _exportHelper.showExportDrawer(),
          onBackToTopPressed: compact ? scrollToTopicDecks : null,
          onStartTutorial: compact ? () {} : _startDictionaryTutorial,
          onNavigateToProfile: widget.onNavigateToProfile,
          compactHubLayout: compact,
          hubHeader: widget.hubHeader,
          topicDeckStrip:
              widget.showTopicDeckStrip ? buildTopicDeckStrip() : null,
          deferConceptLoadUntilVisible: widget.deferConceptLoadUntilVisible,
          conceptsLoadStarted: _hasPerformedConceptLoad,
          conceptsLoadCompleted: _initialLoadCompleted,
          onCardsSectionVisible: _ensureConceptLoadStarted,
          showLanguageSwitchIndicator: _isLanguageSwitchInProgress,
          displayItemsOverride: compact ? _hubDisplayItems() : mergedItems,
          fabOpacity: compact && !_showCardsHubFabs
              ? 0.0
              : (_suppressGenerateFabDuringSwitch
                  ? 0.0
                  : (_isDictionaryScrolling ? 0.5 : 1.0)),
          onScrollActivityChanged: (isScrolling) {
            if (!mounted || _isDictionaryScrolling == isScrolling) return;
            _updateDictionaryScreenState(
              () => _isDictionaryScrolling = isScrolling,
            );
          },
          flashcardsTestingMode: _cardsTestingLayout,
          onFlashcardStackModePressed:
              compact && isLoggedIn ? _toggleCardsFlashcardTestingMode : null,
          itemBuilder: (item, _) => DeferredVisible(
            placeholder: const DictionaryCardDeferredPlaceholder(),
            builder: (context) => _buildDictionaryItem(
              item,
              isTutorialAnchor: _isFirstHubListItem(item),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDictionaryItem(
    PairedDictionaryItem item, {
    bool isTutorialAnchor = false,
  }) {
    final processingStore = context.watch<CardProcessingStore>();
    final isDummyItem = item.conceptId == 0;
    final isPendingItem = processingStore.isPendingPlaceholder(item.conceptId);
    final effectiveSourceCode = _isLanguageSwitchInProgress
        ? (_frozenSourceLanguageCode ?? _controller.sourceLanguageCode)
        : _controller.sourceLanguageCode;
    final effectiveTargetCode = _isLanguageSwitchInProgress
        ? (_frozenTargetLanguageCode ?? _controller.targetLanguageCode)
        : _controller.targetLanguageCode;
    final effectiveLanguageVisibility = _isLanguageSwitchInProgress
        ? (_frozenLanguageVisibility ??
            _languageVisibilityManager.languageVisibility)
        : _languageVisibilityManager.languageVisibility;
    final effectiveLanguagesToShow = _isLanguageSwitchInProgress
        ? (_frozenLanguagesToShow ?? _languageVisibilityManager.languagesToShow)
        : _languageVisibilityManager.languagesToShow;
    final effectiveAllItems = _mergedDisplayItems(processingStore);
    final effectiveLearningScriptCodes = _isLanguageSwitchInProgress
        ? _frozenEffectiveLearningScriptCodes
        : _controller.getEffectiveLearningScriptCodes();
    final uid = _controller.currentUser?.id;
    final l10n = AppLocalizations.of(context)!;
    final showLongPress = !isDummyItem && !isPendingItem && uid != null;
    final editEnabled = showLongPress &&
        userCanEditConcept(
          item,
          uid,
          _allTopics,
          isAdmin: _controller.currentUser?.isAdmin == true,
        );
    final learnAvail = learnCardAvailability(
      item: item,
      currentUserId: uid,
      learningLanguageCode: _controller.targetLanguageCode,
    );
    final learnEnabled = showLongPress;
    final reportEnabled = showLongPress;
    final languagesWithGender = _allLanguages
        .where((language) => language.hasGender)
        .map((language) => language.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = _allLanguages
        .where((language) => language.hasMultipleArticles)
        .map((language) => language.code.toLowerCase())
        .toSet();
    final testingActive =
        widget.compactHubLayout && _cardsTestingLayout && !isDummyItem;
    final facePair = isDummyItem
        ? DictionaryFlashcardFacePair.learning
        : (testingActive
            ? DictionaryFlashcardFacePair.testing
            : DictionaryFlashcardFacePair.learning);
    // Never fall back to every lemma language on the item — that surfaces prior
    // learning languages when visibility was briefly empty after filter/nav.
    final sourceTrimmed = (effectiveSourceCode ?? '').trim();
    final targetTrimmed = (effectiveTargetCode ?? '').trim();
    final fallbackPair = <String>[
      if (sourceTrimmed.isNotEmpty) sourceTrimmed,
      if (targetTrimmed.isNotEmpty &&
          targetTrimmed.toLowerCase() != sourceTrimmed.toLowerCase())
        targetTrimmed,
    ];
    final languagesToShowResolved = isDummyItem
        ? ['en', 'it'] // Dummy: hardcoded English and Italian lemmas
        : _orderedLanguagesForHubItem(
            base: effectiveLanguagesToShow.isNotEmpty
                ? effectiveLanguagesToShow
                : fallbackPair,
            testingMode: testingActive,
            sourceCode: effectiveSourceCode,
            targetCode: effectiveTargetCode,
          );

    final rowPadding = dictionaryCardRowPadding();
    final isLemmaGenerationInProgress =
        processingStore.isBeingProcessed(item.conceptId);

    final card = DictionaryItemWidget(
      key: ValueKey<String>(
        'dict_item_${item.conceptId}_${widget.compactHubLayout}',
      ),
      item: item,
      sourceLanguageCode: effectiveSourceCode,
      targetLanguageCode: effectiveTargetCode,
      enabledLearningScriptCodes: effectiveLearningScriptCodes,
      languagesWithGender: languagesWithGender,
      languagesWithMultipleArticles: languagesWithMultipleArticles,
      languageVisibility: isDummyItem
          ? <String, bool>{} // Dummy: show both EN and IT, no visibility filter
          : effectiveLanguageVisibility,
      languagesToShow: languagesToShowResolved,
      showImage: true,
      showConceptInfo: true,
      showActionButtons: !isDummyItem && !isPendingItem,
      showTopicIconsInCenteredMetadata: widget.compactHubLayout,
      allItems: effectiveAllItems,
      onTap: null,
      onTopicTap: _handleDictionaryItemTopicTap,
      showLongPressActions: showLongPress,
      editEnabled: editEnabled,
      editDisabledMessage:
          editEnabled ? '' : l10n.dictionaryLongPressEditDisabled,
      onEditPressed: () => _handlersHelper.handleEdit(item, null),
      learnEnabled: learnEnabled,
      learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
      onLearnPressed: () => SingleConceptLessonNotifier().request(
        item.conceptId,
        context: context,
      ),
      onLearnBlockedMessage: () => _learnBlockedMessage(item),
      reportEnabled: reportEnabled,
      reportDisabledMessage: l10n.dictionaryLongPressReportDisabled,
      onReportPressed: () => showReportContentDrawer(context, item: item),
      onDelete: isDummyItem ? null : () => _handlersHelper.handleDelete(item),
      onItemUpdated:
          isDummyItem ? null : (updatedItem) => _handleItemUpdated(updatedItem),
      onGenerateMissingLemma:
          isDummyItem ? null : _handleGenerateMissingLemmaForLanguage,
      currentUserId: _controller.currentUser?.id,
      tutorialCardKey: isTutorialAnchor ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey: isTutorialAnchor ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isTutorialAnchor ? _tutorialLemmasKey : null,
      useHubScrollableFaces: !isDummyItem,
      flashcardFacePair: facePair,
      enableHorizontalFlipDrag: kDictionaryCardHorizontalFlipDragEnabled,
      onRefreshConcept:
          isDummyItem || isPendingItem ? null : _refreshConceptInPlace,
      isLemmaGenerationInProgress: isLemmaGenerationInProgress,
      cardOuterPaddingOverride: EdgeInsets.zero,
    );

    if (isDummyItem) {
      return DictionarySwipeableListItem(
        swipeEnabled: false,
        rowPadding: rowPadding,
        onRemoved: () {},
        child: card,
      );
    }

    return DictionarySwipeableListItem(
      key: ValueKey<String>('dict_row_${item.conceptId}'),
      rowPadding: rowPadding,
      swipeEnabled: kDictionaryCardSwipeDismissEnabled,
      onRemoved: () {
        if (!mounted) return;
        _uiDismissedConceptIds.add(item.conceptId);
        _notifyHubListSpacingChanged();
      },
      child: card,
    );
  }

  Future<String?> _learnBlockedMessage(PairedDictionaryItem item) async {
    final user = _controller.currentUser;
    final learningCode =
        (_controller.targetLanguageCode ?? '').trim().toLowerCase();
    if (user == null || learningCode.isEmpty) return null;
    return learnBlockedMessageForNewCard(
      context: context,
      user: user,
      learningLanguageCode: learningCode,
      conceptId: item.conceptId,
    );
  }

  Future<void> _handleGenerateMissingLemmaForLanguage(
    int conceptId,
    String languageCode,
  ) async {
    await generateMissingLemmaForLanguage(
      context,
      conceptId: conceptId,
      languageCode: languageCode,
      refreshConcept: _refreshConceptInPlace,
    );
  }

  void _handleDictionaryItemTopicTap(Map<String, dynamic> topicData) {
    final currentUser = _controller.currentUser;
    if (currentUser == null) return;
    final topicId = topicData['id'] as int?;
    if (topicId == null) return;
    final topic = _allTopics.cast<Topic?>().firstWhere(
          (t) => t?.id == topicId,
          orElse: () => null,
        );
    if (topic == null) return;
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
    );
  }

  String _buildPhraseCountText() {
    final l10n = AppLocalizations.of(context)!;
    final totalConcepts = _controller.totalConceptCount ?? 0;
    final filteredLemmas = _controller.totalItems;
    final conceptLabel = totalConcepts == 1
        ? l10n.dictionaryConceptSingular
        : l10n.dictionaryConceptPlural;
    return '$totalConcepts $conceptLabel • $filteredLemmas ${l10n.dictionaryFilteredLabel}';
  }
}
