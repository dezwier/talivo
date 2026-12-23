part of 'language_learners_tab.dart';

/// Minimum height for ranking card so it doesn't jump when showing 0–2 users (height of 3 user rows).
const double _kRankingCardMinHeight = 225;

/// Leaderboards tab body: filters → ranking section (learning / graduated
/// words) → period nav.
extension _CommunityLeaderboardsTab on _CommunityDrawerTabState {
  Widget _buildLearningWordsSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _kRankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
        title: AppLocalizations.of(context)!.leaderboardLeaderboardLearning,
        titleIcon: Icons.menu_book,
        items: _learningWords.entries,
        isLoading: _learningWords.isLoading,
        initialVisibleCount:
            _CommunityDrawerTabState._leaderboardInitialPageSize,
        total: _learningWords.total,
        onLoadMore: _loadMoreLearningWords,
        isLoadingMore: _learningWords.isLoadingMore,
        bottomMargin: 2,
        itemBuilder: (context, entry, index) {
          return UserLeaderboardItem(
            entry: entry,
            countLabel:
                AppLocalizations.of(context)!.leaderboardCountLabelWords,
            onTap: () => _openUserProfile(entry),
          );
        },
      ),
    );
  }

  Widget _buildGraduatedSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _kRankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
        title: AppLocalizations.of(context)!.leaderboardLeaderboardGraduated,
        titleIcon: Icons.school,
        items: _graduated.entries,
        isLoading: _graduated.isLoading,
        initialVisibleCount:
            _CommunityDrawerTabState._leaderboardInitialPageSize,
        total: _graduated.total,
        onLoadMore: _loadMoreGraduated,
        isLoadingMore: _graduated.isLoadingMore,
        bottomMargin: 2,
        itemBuilder: (context, entry, index) {
          return UserLeaderboardItem(
            entry: entry,
            countLabel:
                AppLocalizations.of(context)!.leaderboardCountLabelWords,
            onTap: () => _openUserProfile(entry),
          );
        },
      ),
    );
  }

  Widget _buildLeaderboardsTab() {
    return ListView(
      controller: _activeScrollControllerForTab(0),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
      children: [
        const SizedBox(height: 15),
        _buildFiltersSection(),
        const SizedBox(height: 5),
        if (_selectedRankingIndex == 0) _buildLearningWordsSection(),
        if (_selectedRankingIndex == 1) _buildGraduatedSection(),
        _buildPeriodNavRow(),
      ],
    );
  }
}
