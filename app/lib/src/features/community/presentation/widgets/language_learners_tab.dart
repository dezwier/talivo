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
  TimeFrame _timeFrame = TimeFrame.allTime;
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

  // Cards Learned section state
  List<LeaderboardEntry> _cardsLearnedEntries = [];
  int _cardsLearnedPage = 1;
  bool _isLoadingCardsLearned = true;
  String? _cardsLearnedError;
  int _cardsLearnedTotal = 0;

  // Time Spent section state
  List<LeaderboardEntry> _timeSpentEntries = [];
  int _timeSpentPage = 1;
  bool _isLoadingTimeSpent = true;
  String? _timeSpentError;
  int _timeSpentTotal = 0;

  // Graduated section state
  List<LeaderboardEntry> _graduatedEntries = [];
  int _graduatedPage = 1;
  bool _isLoadingGraduated = true;
  String? _graduatedError;
  int _graduatedTotal = 0;

  // Language Learners section state (all users list)
  List<LeaderboardEntry> _languageLearnersEntries = [];
  int _languageLearnersPage = 1;
  bool _isLoadingLanguageLearners = true;
  int _languageLearnersTotal = 0;

  /// Which of the 5 rankings is shown: 0=Created, 1=Practiced, 2=Words, 3=Time, 4=Graduated
  int _selectedRankingIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadCardsMade(showLoading: true);
    _loadWordsLearned(showLoading: true);
    _loadCardsLearned(showLoading: true);
    _loadTimeSpent(showLoading: true);
    _loadGraduated(showLoading: true);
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
      _cardsLearnedPage = 1;
      _timeSpentPage = 1;
    });
    _loadCardsMade();
    _loadWordsLearned();
    _loadCardsLearned();
    _loadTimeSpent();
  }

  void _onLanguageSelectionChanged(List<String> selectedLanguages) {
    setState(() {
      _selectedLanguages = selectedLanguages;
      _cardsMadePage = 1;
      _wordsLearnedPage = 1;
      _cardsLearnedPage = 1;
      _timeSpentPage = 1;
    });
    _loadCardsMade();
    _loadWordsLearned();
    _loadCardsLearned();
    _loadTimeSpent();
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

  Future<void> _loadCardsLearned({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingCardsLearned = true;
        _cardsLearnedError = null;
      });
    } else {
      setState(() {
        _cardsLearnedError = null;
      });
    }

    try {
      final result = await UserService.getCardsLearnedLeaderboard(
        _timeFrame,
        _cardsLearnedPage,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _cardsLearnedEntries = result['entries'] as List<LeaderboardEntry>;
            _cardsLearnedTotal = result['total'] as int? ?? 0;
            _isLoadingCardsLearned = false;
          });
        } else {
          setState(() {
            _cardsLearnedError = result['message'] as String? ?? 'Failed to load cards learned leaderboard';
            _isLoadingCardsLearned = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cardsLearnedError = 'Error loading cards learned: ${e.toString()}';
          _isLoadingCardsLearned = false;
        });
      }
    }
  }

  void _onCardsLearnedPageChanged(int newPage) {
    setState(() {
      _cardsLearnedPage = newPage;
    });
    _loadCardsLearned();
  }

  Future<void> _loadTimeSpent({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingTimeSpent = true;
        _timeSpentError = null;
      });
    } else {
      setState(() {
        _timeSpentError = null;
      });
    }

    try {
      final result = await UserService.getTimeSpentLeaderboard(
        _timeFrame,
        _timeSpentPage,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _timeSpentEntries = result['entries'] as List<LeaderboardEntry>;
            _timeSpentTotal = result['total'] as int? ?? 0;
            _isLoadingTimeSpent = false;
          });
        } else {
          setState(() {
            _timeSpentError = result['message'] as String? ?? 'Failed to load time spent leaderboard';
            _isLoadingTimeSpent = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _timeSpentError = 'Error loading time spent: ${e.toString()}';
          _isLoadingTimeSpent = false;
        });
      }
    }
  }

  void _onTimeSpentPageChanged(int newPage) {
    setState(() {
      _timeSpentPage = newPage;
    });
    _loadTimeSpent();
  }

  Future<void> _loadGraduated({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingGraduated = true;
        _graduatedError = null;
      });
    } else {
      setState(() {
        _graduatedError = null;
      });
    }

    try {
      final result = await UserService.getGraduatedLeaderboard(
        _timeFrame,
        _graduatedPage,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _graduatedEntries = result['entries'] as List<LeaderboardEntry>;
            _graduatedTotal = result['total'] as int? ?? 0;
            _isLoadingGraduated = false;
          });
        } else {
          setState(() {
            _graduatedError = result['message'] as String? ?? 'Failed to load graduated leaderboard';
            _isLoadingGraduated = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _graduatedError = 'Error loading graduated: ${e.toString()}';
          _isLoadingGraduated = false;
        });
      }
    }
  }

  void _onGraduatedPageChanged(int newPage) {
    setState(() {
      _graduatedPage = newPage;
    });
    _loadGraduated();
  }

  Future<void> _loadLanguageLearners({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingLanguageLearners = true;
      });
    }

    try {
      final result = await UserService.getAllUsersList(_languageLearnersPage, pageSize: 5);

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

  /// Small ranking toggle button, same style as day chart in profile.
  Widget _buildRankingButton(int index, IconData icon, String tooltip) {
    final isSelected = _selectedRankingIndex == index;
    return Tooltip(
      message: tooltip,
      waitDuration: Duration.zero,
      excludeFromSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() {
              _selectedRankingIndex = index;
            });
          },
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              icon,
              size: 15,
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
        ),
      ),
    );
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
          const SizedBox(width: 8),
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
          // Show world emoji (all languages) or single language flag
          if (allSelected)
            Text(
              '🌍',
              style: Theme.of(context).textTheme.bodyLarge,
            )
          else if (singleLanguageSelected && selectedLanguageCode != null)
            Text(
              LanguageEmoji.getEmoji(selectedLanguageCode),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          const SizedBox(width: 30),
          _buildRankingButton(0, Icons.edit_outlined, 'Created'),
          const SizedBox(width: 2),
          _buildRankingButton(3, Icons.access_time, 'Time'),
          const SizedBox(width: 2),
          _buildRankingButton(1, Icons.fitness_center, 'Practiced'),
          const SizedBox(width: 2),
          _buildRankingButton(4, Icons.school, 'Graduated'),
          const SizedBox(width: 2),
          _buildRankingButton(2, Icons.abc, 'Words'),
        ],
      ),
    );
  }

  Widget _buildCardsMadeSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Created',
      titleIcon: Icons.edit_outlined,
      items: _cardsMadeEntries,
      isLoading: _isLoadingCardsMade,
      currentPage: _cardsMadePage,
      totalItems: _cardsMadeTotal,
      onPageChanged: _onCardsMadePageChanged,
      itemsPerPage: 3,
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
      title: 'Words',
      titleIcon: Icons.abc,
      items: _wordsLearnedEntries,
      isLoading: _isLoadingWordsLearned,
      currentPage: _wordsLearnedPage,
      totalItems: _wordsLearnedTotal,
      onPageChanged: _onWordsLearnedPageChanged,
      itemsPerPage: 3,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: 'words',
          onTap: () => _openUserProfile(entry),
        );
      },
    );
  }

  Widget _buildCardsLearnedSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Practiced',
      titleIcon: Icons.fitness_center,
      items: _cardsLearnedEntries,
      isLoading: _isLoadingCardsLearned,
      currentPage: _cardsLearnedPage,
      totalItems: _cardsLearnedTotal,
      onPageChanged: _onCardsLearnedPageChanged,
      itemsPerPage: 3,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: 'cards',
          onTap: () => _openUserProfile(entry),
        );
      },
    );
  }

  Widget _buildTimeSpentSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Time',
      titleIcon: Icons.access_time,
      items: _timeSpentEntries,
      isLoading: _isLoadingTimeSpent,
      currentPage: _timeSpentPage,
      totalItems: _timeSpentTotal,
      onPageChanged: _onTimeSpentPageChanged,
      itemsPerPage: 3,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: '',
          onTap: () => _openUserProfile(entry),
          formatCount: (c) => c >= 3600
              ? '${(c / 3600).round()} h'
              : '${(c / 60).round()} min',
        );
      },
        );
  }

  Widget _buildGraduatedSection() {
    return SectionCard<LeaderboardEntry>(
      title: 'Graduated',
      titleIcon: Icons.school,
      items: _graduatedEntries,
      isLoading: _isLoadingGraduated,
      currentPage: _graduatedPage,
      totalItems: _graduatedTotal,
      onPageChanged: _onGraduatedPageChanged,
      itemsPerPage: 3,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: 'cards',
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
          titleIcon: Icons.people_outline,
          items: _languageLearnersEntries,
          isLoading: _isLoadingLanguageLearners,
          currentPage: _languageLearnersPage,
          totalItems: _languageLearnersTotal,
          onPageChanged: _onLanguageLearnersPageChanged,
          itemsPerPage: 5,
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

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    // Handle errors (show retry if all five leaderboards failed)
    final hasError = _cardsMadeError != null &&
        _wordsLearnedError != null &&
        _cardsLearnedError != null &&
        _timeSpentError != null &&
        _graduatedError != null;
    if (hasError) {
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
                _cardsMadeError ??
                    _wordsLearnedError ??
                    _cardsLearnedError ??
                    _timeSpentError ??
                    _graduatedError ??
                    'Unknown error',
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
                  _loadCardsLearned(showLoading: true);
                  _loadTimeSpent(showLoading: true);
                  _loadGraduated(showLoading: true);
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
          _loadCardsLearned(),
          _loadTimeSpent(),
          _loadGraduated(),
          _loadLanguageLearners(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
        children: [
          _buildSectionTitle('Rankings', Icons.leaderboard_outlined),
          _buildFiltersSection(),
          // Show only the selected ranking
          if (_selectedRankingIndex == 0) _buildCardsMadeSection(),
          if (_selectedRankingIndex == 1) _buildCardsLearnedSection(),
          if (_selectedRankingIndex == 2) _buildWordsLearnedSection(),
          if (_selectedRankingIndex == 3) _buildTimeSpentSection(),
          if (_selectedRankingIndex == 4) _buildGraduatedSection(),
          _buildLanguageLearnersSection(),
        ],
      ),
    );
  }
}
