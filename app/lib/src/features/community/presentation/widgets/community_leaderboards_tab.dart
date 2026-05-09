part of 'language_learners_tab.dart';

/// Minimum height for ranking card so it doesn't jump when showing 0–2 users (height of 3 user rows).
const double _kRankingCardMinHeight = 225;

/// Leaderboards tab body: filters → ranking section (cards made / learned /
/// graduated) → period nav → premium trophies CTA.
extension _CommunityLeaderboardsTab on _CommunityDrawerTabState {
  Widget _buildCardsMadeSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _kRankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardCreated,
      titleIcon: Icons.edit_outlined,
      items: _cardsMadeEntries,
      isLoading: _isLoadingCardsMade,
      initialVisibleCount: _CommunityDrawerTabState._leaderboardInitialPageSize,
      total: _cardsMadeTotal,
      onLoadMore: _loadMoreCardsMade,
      isLoadingMore: _isLoadingMoreCardsMade,
      bottomMargin: 2,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: AppLocalizations.of(context)!.leaderboardCountLabelCards,
          onTap: () => _openUserProfile(entry),
        );
      },
    ),
    );
  }

  Widget _buildCardsLearnedSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _kRankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardLearning,
      titleIcon: Icons.menu_book,
      items: _cardsLearnedEntries,
      isLoading: _isLoadingCardsLearned,
      initialVisibleCount: _CommunityDrawerTabState._leaderboardInitialPageSize,
      total: _cardsLearnedTotal,
      onLoadMore: _loadMoreCardsLearned,
      isLoadingMore: _isLoadingMoreCardsLearned,
      bottomMargin: 2,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: AppLocalizations.of(context)!.leaderboardCountLabelCards,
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
      items: _graduatedEntries,
      isLoading: _isLoadingGraduated,
      initialVisibleCount: _CommunityDrawerTabState._leaderboardInitialPageSize,
      total: _graduatedTotal,
      onLoadMore: _loadMoreGraduated,
      isLoadingMore: _isLoadingMoreGraduated,
      bottomMargin: 2,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: AppLocalizations.of(context)!.leaderboardCountLabelCards,
          onTap: () => _openUserProfile(entry),
        );
      },
    ),
    );
  }

  Widget _buildPremiumTrophiesCta() {
    final isSubscriber = Provider.of<AuthProvider>(context, listen: false).currentUser?.isSubscriber ?? false;
    if (isSubscriber || widget.onOpenPremiumDrawer == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.leaderboardPremiumTrophiesMessage,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: widget.onOpenPremiumDrawer,
              icon: const Icon(Icons.workspace_premium, size: 20),
              label: Text(
                l10n.premiumCta,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: AppTypography.scaleFontSize(16),
                ),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
        ],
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
        if (_selectedRankingIndex == 0) _buildCardsMadeSection(),
        if (_selectedRankingIndex == 1) _buildCardsLearnedSection(),
        if (_selectedRankingIndex == 2) _buildGraduatedSection(),
        _buildPeriodNavRow(),
        const SizedBox(height: 10),
        _buildPremiumTrophiesCta(),
      ],
    );
  }
}
