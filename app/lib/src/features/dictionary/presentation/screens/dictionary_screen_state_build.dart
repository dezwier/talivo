part of 'dictionary_screen.dart';

/// [DictionaryScreenState] build tree and per-row item construction.
extension _DictionaryScreenStateBuild on DictionaryScreenState {
  Widget buildDictionaryScreen(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    _followConnection(isOnline: isOnline);
    // Without a connection: nothing that changes data or asks the AI is shown, here or on a card.
    final readOnly = !isOnline;
    if (widget.isCurrentTab) {
      StartupTrace.mark('dictionary_tab_visible');
    }
    if ((widget.isCurrentTab || widget.forceInitialLoad) &&
        !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _performInitialLoad();
      });
    }
    context.watch<CardProcessingStore>(); // a card being made changes the list
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _hubListSpacing]),
      builder: (context, _) {
        final isLoggedIn = _controller.currentUser != null;
        if (_controller.errorMessage != null) {
          final errorView = DictionaryErrorView(
            errorMessage: isOnline
                ? _controller.errorMessage!
                : l10n.offlinePlaceholderTitle,
            offlineDetailMessage:
                isOnline ? null : l10n.offlineReconnectAndRetry,
            onRetry: _controller.refresh,
            isOffline: !isOnline,
            retryLabel: l10n.commonRetry,
          );
          return Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.hubHeader != null) widget.hubHeader!,
                Expanded(child: errorView),
              ],
            ),
          );
        }

        if (widget.isCurrentTab &&
            !_controller.isLoading &&
            !_controller.isRefreshing &&
            _initialLoadCompleted &&
            _controller.errorMessage == null) {
          StartupTrace.mark('dictionary_first_interactive');
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncFilteredCardCountNotifier();
        });
        final items = _hubDisplayItems();
        final test = CardsView.instance.test;
        // A word's small card.
        Widget wordTile(PairedDictionaryItem item, VoidCallback? onTap) => WordCardTile(
              item: item,
              // The logged-out dummy card is English and Italian.
              nativeLanguage: item.conceptId == 0 ? 'en' : _controller.sourceLanguageCode,
              learningLanguage: item.conceptId == 0 ? 'it' : _controller.targetLanguageCode,
              test: test && item.conceptId != 0,
              onTap: onTap,
            );

        return DictionaryScreenBody(
          scrollController: _scrollController,
          scaffoldKey: _scaffoldKey,
          controller: _controller,
          filterButtonKey: _filterButtonKey,
          createButtonKey: _createFabKey,
          isLoggedIn: isLoggedIn,
          readOnly: readOnly,
          onRefresh: _onDictionaryRefresh,
          onFilterPressed: isLoggedIn
              ? () {
                  _ensureConceptLoadStarted();
                  showFilteringMenu(context);
                }
              : null,
          onNavigateToProfile: widget.onNavigateToProfile,
          hubHeader: widget.hubHeader,
          deferConceptLoadUntilVisible: widget.deferConceptLoadUntilVisible,
          conceptsLoadStarted: _hasPerformedConceptLoad,
          conceptsLoadCompleted: _initialLoadCompleted,
          showLanguageSwitchIndicator: _isLanguageSwitchInProgress,
          items: items,
          fabOpacityListenable: _fabOpacity,
          onCreatePressed: widget.onCreatePressed,
          tileBuilder: (context, index) {
            final item = items[index];
            return _tileAnchors.anchor(
              item.conceptId,
              wordTile(item, () => _updateDictionaryScreenState(() => _openConceptId = item.conceptId)),
            );
          },
          fullCards: _openConceptId == null || items.isEmpty
              ? null
              : CardStackView(
                  key: ValueKey<int>(_openConceptId!),
                  itemCount: items.length,
                  initialIndex: items.indexWhere((item) => item.conceptId == _openConceptId),
                  onClose: () => _updateDictionaryScreenState(() => _openConceptId = null),
                  onNearEnd: _controller.loadMoreDictionary,
                  tiles: _tileAnchors.tiles(
                    [for (final item in items) item.conceptId],
                    build: (context, id) => wordTile(items.firstWhere((item) => item.conceptId == id), null),
                  ),
                  // As wide as a phone's card on a wider screen.
                  itemBuilder: (context, index) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _buildDictionaryItem(items[index], readOnly: readOnly),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildDictionaryItem(PairedDictionaryItem item, {required bool readOnly}) {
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
    final showLongPress = !readOnly && !isDummyItem && !isPendingItem && uid != null;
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
    final testingActive = CardsView.instance.test && !isDummyItem;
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
        'dict_item_${item.conceptId}',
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
      showTopicIconsInCenteredMetadata: true,
      allItems: effectiveAllItems,
      onTap: null,
      // A deck opens with its own controls: edit, follow, share.
      onTopicTap: readOnly ? null : _handleDictionaryItemTopicTap,
      showLongPressActions: showLongPress,
      editEnabled: editEnabled,
      editDisabledMessage:
          editEnabled ? '' : l10n.dictionaryLongPressEditDisabled,
      onEditPressed: () => _handlersHelper.handleEdit(item, null),
      learnEnabled: learnEnabled,
      learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
      onLearnPressed: () {
        if (_isOffline) return;
        SingleConceptLessonNotifier().request(item.conceptId, kind: item.kind, context: context);
      },
      onLearnBlockedMessage: () => _learnBlockedMessage(item),
      reportEnabled: reportEnabled,
      reportDisabledMessage: l10n.dictionaryLongPressReportDisabled,
      onReportPressed: () {
        if (!_isOffline) showReportContentDrawer(context, item: item);
      },
      onDelete: isDummyItem || readOnly ? null : () => _handlersHelper.handleDelete(item),
      onItemUpdated:
          isDummyItem ? null : (updatedItem) => _handleItemUpdated(updatedItem),
      currentUserId: _controller.currentUser?.id,
      useHubScrollableFaces: !isDummyItem,
      flashcardFacePair: facePair,
      enableHorizontalFlipDrag: kDictionaryCardHorizontalFlipDragEnabled,
      isLemmaGenerationInProgress: isLemmaGenerationInProgress,
      isFromCache: _isLanguageSwitchInProgress || _controller.isShowingCachedPage || _controller.showsKeptList,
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
    if (_isOffline) return null;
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

  void _handleDictionaryItemTopicTap(Map<String, dynamic> topicData) {
    if (_isOffline) return;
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
}
