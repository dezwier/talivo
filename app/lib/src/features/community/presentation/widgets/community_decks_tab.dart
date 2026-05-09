part of 'language_learners_tab.dart';

/// Community decks tab body: private/shared decks then public community decks.
extension _CommunityDecksTab on _CommunityDrawerTabState {
  Widget _buildCommunityDecksTab() {
    return ListView(
      controller: _activeScrollControllerForTab(2),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
      children: [
        _buildSectionTitle(
          'Private & Shared Decks',
          Icons.style_outlined,
        ),
        const SizedBox(height: 4),
        const TopicDecksCardSection(),
        const SizedBox(height: 16),
        _buildSectionTitle(
          AppLocalizations.of(context)!.topicsCommunityDecks,
          Icons.public,
        ),
        const SizedBox(height: 4),
        const CommunityDecksCardSection(),
      ],
    );
  }
}
