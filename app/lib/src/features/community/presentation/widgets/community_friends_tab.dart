part of 'language_learners_tab.dart';

/// Friends tab body: friends list + community language learners list, both
/// driven by inline search fields.
extension _CommunityFriendsTab on _CommunityDrawerTabState {
  Widget _buildFriendsSection() {
    final filteredEntries = _friendsEntries
        .where((entry) => _entryMatchesSearch(entry, _friendsSearchQuery))
        .toList();
    final isSearching = _friendsSearchQuery.isNotEmpty;
    final l10n = AppLocalizations.of(context)!;
    final noResultsMessage = isSearching
        ? l10n.communityNoFriendsMatchSearch
        : l10n.communityNoFriendsYet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeaderWithInlineSearch(
          title: l10n.communityFriendsTitle,
          icon: Icons.people,
          controller: _friendsSearchController,
          focusNode: _friendsSearchFocusNode,
        ),
        if (!_isLoadingFriends && filteredEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: Text(
              noResultsMessage,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
          )
        else
          SectionCard<LeaderboardEntry>(
            title: l10n.communityFriendsTitle,
            titleIcon: Icons.people,
            items: filteredEntries,
            isLoading: _isLoadingFriends,
            initialVisibleCount: _CommunityDrawerTabState._initialPageSize,
            total: isSearching ? filteredEntries.length : _friendsTotal,
            onLoadMore: isSearching ? null : _loadMoreFriends,
            isLoadingMore: isSearching ? false : _isLoadingMoreFriends,
            showVerticalTitle: false,
            itemBuilder: (context, entry, index) {
              return UserLeaderboardItem(
                entry: entry,
                countLabel: '',
                onTap: () => _openUserProfile(entry),
                showRank: false,
              );
            },
          ),
      ],
    );
  }

  Widget _buildLanguageLearnersSection() {
    final filteredEntries = _languageLearnersEntries
        .where((entry) => _entryMatchesSearch(entry, _languageLearnersSearchQuery))
        .toList();
    final isSearching = _languageLearnersSearchQuery.isNotEmpty;
    final l10n = AppLocalizations.of(context)!;
    final noResultsMessage = isSearching
        ? l10n.communityNoLanguageLearnersMatchSearch
        : l10n.communityNoLanguageLearnersYet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeaderWithInlineSearch(
          title: l10n.leaderboardLanguageLearnersTitle,
          icon: Icons.people_outline,
          controller: _languageLearnersSearchController,
          focusNode: _languageLearnersSearchFocusNode,
        ),
        if (!_isLoadingLanguageLearners && filteredEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: Text(
              noResultsMessage,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
          )
        else
          SectionCard<LeaderboardEntry>(
          title: l10n.leaderboardLanguageLearnersTitle,
          titleIcon: Icons.people_outline,
          items: filteredEntries,
          isLoading: _isLoadingLanguageLearners,
          initialVisibleCount: _CommunityDrawerTabState._initialPageSize,
          total: isSearching ? filteredEntries.length : _languageLearnersTotal,
          onLoadMore: isSearching ? null : _loadMoreLanguageLearners,
          isLoadingMore: isSearching ? false : _isLoadingMoreLanguageLearners,
          showVerticalTitle: false,
          itemBuilder: (context, entry, index) {
            return UserLeaderboardItem(
              entry: entry,
              countLabel: '',
              onTap: () => _openUserProfile(entry),
              showRank: false,
            );
          },
        ),
      ],
    );
  }

  Widget _buildFriendsTab() {
    return ListView(
      controller: _activeScrollControllerForTab(1),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 16.0),
      children: [
        _buildFriendsSection(),
        _buildLanguageLearnersSection(),
      ],
    );
  }
}
