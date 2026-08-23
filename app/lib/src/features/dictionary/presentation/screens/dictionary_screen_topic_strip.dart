part of 'dictionary_screen.dart';

extension _DictionaryScreenTopicStrip on DictionaryScreenState {
  Widget buildTopicDeckStrip() {
    final hubTopics = _personalHubTopics();
    final hubIds = hubTopics.map((t) => t.id).toSet();
    final allSelected = TopicDeckHubSelection.isAllSelected(
      selectedTopicIds: _controller.selectedTopicIds,
      hubTopicIds: hubIds,
    );
    final highlighted = TopicDeckHubSelection.highlightedTopicIds(
      selectedTopicIds: _controller.selectedTopicIds,
      hubTopicIds: hubIds,
    );
    final isLoggedIn = _controller.currentUser != null;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    final l10n = AppLocalizations.of(context)!;
    final titleActions = <Widget>[
      if (isLoggedIn && isOnline)
        HeaderChipButton(
          key: _filterButtonKey,
          icon: Icons.filter_list,
          label: l10n.filterFiltersTitle,
          onPressed: () {
            _ensureConceptLoadStarted();
            showFilteringMenu(context);
          },
        ),
      if (isLoggedIn)
        HeaderChipButton(
          icon: _cardsTestingLayout ? Icons.school : Icons.menu_book,
          tooltip: _cardsTestingLayout
              ? l10n.dictionaryCardsFabTestingMode
              : l10n.dictionaryCardsFabLearningMode,
          onPressed: _toggleCardsFlashcardTestingMode,
        ),
    ];
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 16),
            child: Divider(
              height: 1,
              thickness: 1,
              color: colorScheme.outline.withValues(alpha: 0.22),
            ),
          ),
          TopicDeckChipsRow(
            titleKey: _topicDecksTitleKey,
            topics: hubTopics,
            selectedTopicIds: highlighted,
            isLoading: _isLoadingTopics,
            enabled: isLoggedIn,
            titleActions: titleActions,
            leadingBuilder: (width, height) {
              return TopicDeckAllTile(
                label: l10n.cardsAllDecks,
                selected: allSelected,
                enabled: isLoggedIn,
                width: width,
                height: height,
                onPressed: () => _selectAllTopicDecks(hubIds),
              );
            },
            onTopicPressed: _selectSingleTopicDeck,
            onTopicLongPressed: _openHubTopicDrawer,
            onManagePressed: _openManageTopicDecks,
          ),
        ],
      ),
    );
  }

  void _selectAllTopicDecks(Set<int> allIds) {
    _controller.batchUpdateFilters(
      topicIds: allIds,
      showLemmasWithoutTopic: true,
    );
    _ensureConceptLoadStarted();
    unawaited(_persistCardsFilterPrefs());
  }

  void _selectSingleTopicDeck(Topic topic) {
    _controller.batchUpdateFilters(
      topicIds: {topic.id},
      showLemmasWithoutTopic: false,
    );
    _ensureConceptLoadStarted();
    unawaited(_persistCardsFilterPrefs());
  }

  Future<void> _openHubTopicDrawer(Topic topic) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    final currentUser =
        Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (currentUser == null) return;
    final latestTopic = await TopicService.getTopic(topic.id);
    if (!mounted) return;
    showTopicDrawer(
      context: context,
      topic: latestTopic ?? topic,
      currentUser: currentUser,
    );
  }

  void _openManageTopicDecks() {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (_controller.currentUser == null) return;
    showCommunityDecksDrawer(context);
  }
}
