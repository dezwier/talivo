import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/section_card.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_leaderboard_item.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart';
import 'package:archipelago/src/features/community/presentation/widgets/community_filter_sheet.dart';
import 'package:archipelago/src/utils/language_emoji.dart';

class LanguageLearnersTab extends StatefulWidget {
  const LanguageLearnersTab({super.key});

  @override
  State<LanguageLearnersTab> createState() => _LanguageLearnersTabState();
}

class _LanguageLearnersTabState extends State<LanguageLearnersTab> with AutomaticKeepAliveClientMixin {
  // Shared filters
  TimeFrame _timeFrame = TimeFrame.week;
  List<String> _selectedLanguages = []; // Empty means all languages

  // Cards Made section state
  List<LeaderboardEntry> _cardsMadeEntries = [];
  int _cardsMadePage = 1;
  bool _isLoadingCardsMade = true;
  String? _cardsMadeError;
  int _cardsMadeTotal = 0;

  // Words Learned section state
  List<LeaderboardEntry> _wordsLearnedEntries = [];
  int _wordsLearnedPage = 1;
  bool _isLoadingWordsLearned = true;
  String? _wordsLearnedError;
  int _wordsLearnedTotal = 0;

  // Language Learners section state
  List<LeaderboardEntry> _languageLearnersEntries = [];
  int _languageLearnersPage = 1;
  bool _isLoadingLanguageLearners = true;
  int _languageLearnersTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadCardsMade(showLoading: true);
    _loadWordsLearned(showLoading: true);
    _loadLanguageLearners(showLoading: true);
  }

  Future<void> _loadCardsMade({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingCardsMade = true;
        _cardsMadeError = null;
      });
    } else {
      // Don't show loading spinner on refresh, keep old content
      setState(() {
        _cardsMadeError = null;
      });
    }

    try {
      final result = await UserService.getCardsMadeLeaderboard(
        _timeFrame,
        _cardsMadePage,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _cardsMadeEntries = result['entries'] as List<LeaderboardEntry>;
            _cardsMadeTotal = result['total'] as int? ?? 0;
            _isLoadingCardsMade = false;
          });
        } else {
          setState(() {
            _cardsMadeError = result['message'] as String? ?? 'Failed to load cards made leaderboard';
            _isLoadingCardsMade = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cardsMadeError = 'Error loading cards made: ${e.toString()}';
          _isLoadingCardsMade = false;
        });
      }
    }
  }

  Future<void> _loadWordsLearned({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingWordsLearned = true;
        _wordsLearnedError = null;
      });
    } else {
      // Don't show loading spinner on refresh, keep old content
      setState(() {
        _wordsLearnedError = null;
      });
    }

    try {
      final result = await UserService.getWordsLearnedLeaderboard(
        _timeFrame,
        _wordsLearnedPage,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _wordsLearnedEntries = result['entries'] as List<LeaderboardEntry>;
            _wordsLearnedTotal = result['total'] as int? ?? 0;
            _isLoadingWordsLearned = false;
          });
        } else {
          setState(() {
            _wordsLearnedError = result['message'] as String? ?? 'Failed to load words learned leaderboard';
            _isLoadingWordsLearned = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _wordsLearnedError = 'Error loading words learned: ${e.toString()}';
          _isLoadingWordsLearned = false;
        });
      }
    }
  }

  void _onTimeFrameChanged(TimeFrame timeFrame) {
    setState(() {
      _timeFrame = timeFrame;
      _cardsMadePage = 1;
      _wordsLearnedPage = 1;
    });
    _loadCardsMade();
    _loadWordsLearned();
  }

  void _onLanguageSelectionChanged(List<String> selectedLanguages) {
    setState(() {
      _selectedLanguages = selectedLanguages;
      _cardsMadePage = 1;
      _wordsLearnedPage = 1;
    });
    _loadCardsMade();
    _loadWordsLearned();
  }

  void _onCardsMadePageChanged(int newPage) {
    setState(() {
      _cardsMadePage = newPage;
    });
    _loadCardsMade();
  }

  void _onWordsLearnedPageChanged(int newPage) {
    setState(() {
      _wordsLearnedPage = newPage;
    });
    _loadWordsLearned();
  }

  Future<void> _loadLanguageLearners({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingLanguageLearners = true;
      });
    }

    try {
      final result = await UserService.getAllUsersList(_languageLearnersPage);

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _languageLearnersEntries = result['entries'] as List<LeaderboardEntry>;
            _languageLearnersTotal = result['total'] as int? ?? 0;
            _isLoadingLanguageLearners = false;
          });
        } else {
          setState(() {
            _isLoadingLanguageLearners = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingLanguageLearners = false;
        });
      }
    }
  }

  void _onLanguageLearnersPageChanged(int newPage) {
    setState(() {
      _languageLearnersPage = newPage;
    });
    _loadLanguageLearners();
  }

  void _openUserProfile(LeaderboardEntry entry) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to view user profiles'),
        ),
      );
      return;
    }

    showUserProfileDrawer(
      context: context,
      viewedUser: entry.user,
      currentUser: currentUser,
    );
  }

  @override
  bool get wantKeepAlive => true;

  Widget _buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 16.0, 0.0, 12.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return _buildSectionTitle('Leaderboards', Icons.leaderboard_outlined);
  }

  Widget _buildFiltersSection() {
    final languagesProvider = Provider.of<LanguagesProvider>(context);
    final languages = languagesProvider.languages;
    final allLanguageCodes = languages.map((l) => l.code).toSet();
    final allSelected = _selectedLanguages.isEmpty || 
        (_selectedLanguages.length == allLanguageCodes.length &&
         allLanguageCodes.every((code) => _selectedLanguages.contains(code)));
    final singleLanguageSelected = _selectedLanguages.length == 1;
    final selectedLanguageCode = singleLanguageSelected ? _selectedLanguages.first : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 0.0),
      child: Row(
        children: [
          TimeFrameSelector(
            selectedTimeFrame: _timeFrame,
            onTimeFrameChanged: _onTimeFrameChanged,
          ),
          const SizedBox(width: 12),
          // Filter button with language indicator
          IconButton(
            onPressed: () {
              showCommunityFilterSheet(
                context: context,
                languages: languages,
                selectedLanguages: _selectedLanguages.isEmpty 
                    ? List<String>.from(allLanguageCodes)  // Pass all if empty (default)
                    : _selectedLanguages,
                isLoadingLanguages: languagesProvider.isLoading,
                onLanguagesChanged: _onLanguageSelectionChanged,
              );
            },
            icon: Icon(
              Icons.filter_list,
              color: !allSelected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            tooltip: 'Filter',
          ),
          // Show "All languages" or single language flag
          if (allSelected)
            Text(
              'All languages',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
            )
          else if (singleLanguageSelected && selectedLanguageCode != null)
            Text(
              LanguageEmoji.getEmoji(selectedLanguageCode),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
        ],
      ),
    );
  }

  Widget _buildCardsMadeSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Cards Made',
      items: _cardsMadeEntries,
      isLoading: _isLoadingCardsMade, // Only show loading on initial load
      currentPage: _cardsMadePage,
      totalItems: _cardsMadeTotal,
      onPageChanged: _onCardsMadePageChanged,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: 'cards',
          onTap: () => _openUserProfile(entry),
        );
      },
    );
  }

  Widget _buildWordsLearnedSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Words Learned',
      items: _wordsLearnedEntries,
      isLoading: _isLoadingWordsLearned, // Only show loading on initial load
      currentPage: _wordsLearnedPage,
      totalItems: _wordsLearnedTotal,
      onPageChanged: _onWordsLearnedPageChanged,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: 'words',
          onTap: () => _openUserProfile(entry),
        );
      },
    );
  }

  Widget _buildLanguageLearnersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Language Learners', Icons.people_outline),
        SectionCard<LeaderboardEntry>(
          title: 'Language Learners',
          items: _languageLearnersEntries,
          isLoading: _isLoadingLanguageLearners, // Only show loading on initial load
          currentPage: _languageLearnersPage,
          totalItems: _languageLearnersTotal,
          onPageChanged: _onLanguageLearnersPageChanged,
          showVerticalTitle: false, // Hide vertical title column
          itemBuilder: (context, entry, index) {
            return UserLeaderboardItem(
              entry: entry,
              countLabel: '', // No count for simple user list
              onTap: () => _openUserProfile(entry),
              showRank: false, // Hide # counts
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    // Handle errors
    if (_cardsMadeError != null && _wordsLearnedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Error loading leaderboards',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _cardsMadeError ?? _wordsLearnedError ?? 'Unknown error',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  _loadCardsMade(showLoading: true);
                  _loadWordsLearned(showLoading: true);
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadCardsMade(),
          _loadWordsLearned(),
          _loadLanguageLearners(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildHeader(),
          _buildFiltersSection(),
          _buildCardsMadeSection(),
          _buildWordsLearnedSection(),
          _buildLanguageLearnersSection(),
        ],
      ),
    );
  }
}
