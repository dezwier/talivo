import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/section_card.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_leaderboard_item.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab_period.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';

part 'community_filters_panel.dart';
part 'community_leaderboards_tab.dart';
part 'community_friends_tab.dart';
part 'community_decks_tab.dart';

class CommunityDrawerTab extends StatefulWidget {
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when at top shrinks the sheet.
  final ScrollController? scrollController;
  /// When set, free users see a premium CTA below rankings; tapping the button calls this (e.g. close sheet and open premium drawer).
  final VoidCallback? onOpenPremiumDrawer;

  const CommunityDrawerTab({super.key, this.scrollController, this.onOpenPremiumDrawer});

  @override
  State<CommunityDrawerTab> createState() => _CommunityDrawerTabState();
}

class _CommunityDrawerTabState extends State<CommunityDrawerTab>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  // Shared filters
  TimeFrame _timeFrame = TimeFrame.week;
  List<String> _selectedLanguages = []; // Empty means all languages

  // Leaderboard sections: show 5 by default, then load 5 more.
  static const int _leaderboardInitialPageSize = 5;
  // Friends/language learners also show 5 by default.
  static const int _initialPageSize = 5;
  static const int _loadMorePageSize = 5;

  // Cards Made section state
  List<LeaderboardEntry> _cardsMadeEntries = [];
  int _cardsMadeTotal = 0;
  bool _isLoadingCardsMade = true;
  bool _isLoadingMoreCardsMade = false;
  String? _cardsMadeError;

  // Cards Learned section state
  List<LeaderboardEntry> _cardsLearnedEntries = [];
  int _cardsLearnedTotal = 0;
  bool _isLoadingCardsLearned = true;
  bool _isLoadingMoreCardsLearned = false;
  String? _cardsLearnedError;

  // Graduated section state
  List<LeaderboardEntry> _graduatedEntries = [];
  int _graduatedTotal = 0;
  bool _isLoadingGraduated = true;
  bool _isLoadingMoreGraduated = false;
  String? _graduatedError;

  // Language Learners section state (all users list)
  List<LeaderboardEntry> _languageLearnersEntries = [];
  int _languageLearnersTotal = 0;
  bool _isLoadingLanguageLearners = true;
  bool _isLoadingMoreLanguageLearners = false;
  String _languageLearnersSearchQuery = '';

  // Friends section state
  List<LeaderboardEntry> _friendsEntries = [];
  int _friendsTotal = 0;
  bool _isLoadingFriends = true;
  bool _isLoadingMoreFriends = false;
  String _friendsSearchQuery = '';

  final TextEditingController _friendsSearchController = TextEditingController();
  final FocusNode _friendsSearchFocusNode = FocusNode();
  final TextEditingController _languageLearnersSearchController = TextEditingController();
  final FocusNode _languageLearnersSearchFocusNode = FocusNode();
  late final TabController _tabController;

  /// Which of the 3 rankings is shown: 0=Created, 1=Learning, 2=Graduated
  int _selectedRankingIndex = 0;

  /// Period offset: 0 = current week/month/year, -1 = previous, -2 = two ago, etc.
  int _periodOffset = 0;

  /// Minimum (most negative) period offset that still has period start >= 1 Dec 2025.
  int get _minPeriodOffset =>
      languageLearnersMinPeriodOffset(_timeFrame, DateTime.now().toUtc());

  /// Period offset clamped so we never request/display before 1 Dec 2025.
  int get _effectivePeriodOffset {
    final min = _minPeriodOffset;
    return _periodOffset < min ? min : _periodOffset;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() {});
        }
      });
    _loadCardsMade(showLoading: true);
    _loadCardsLearned(showLoading: true);
    _loadGraduated(showLoading: true);
    _loadLanguageLearners(showLoading: true);
    _loadFriends(showLoading: true);

    _friendsSearchController.addListener(() {
      setState(() {
        _friendsSearchQuery = _friendsSearchController.text.trim().toLowerCase();
      });
    });
    _languageLearnersSearchController.addListener(() {
      setState(() {
        _languageLearnersSearchQuery =
            _languageLearnersSearchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _friendsSearchController.dispose();
    _friendsSearchFocusNode.dispose();
    _languageLearnersSearchController.dispose();
    _languageLearnersSearchFocusNode.dispose();
    super.dispose();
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
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: 0,
        limit: _leaderboardInitialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _cardsMadeEntries = result['entries'] as List<LeaderboardEntry>;
            _cardsMadeTotal = result['total'] as int? ?? _cardsMadeEntries.length;
            _isLoadingCardsMade = false;
          });
        } else {
          setState(() {
            _cardsMadeError = result['message'] as String? ?? AppLocalizations.of(context)!.leaderboardLeaderboardLoadFailed;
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

  Future<void> _loadMoreCardsMade() async {
    if (_isLoadingMoreCardsMade || _cardsMadeEntries.length >= _cardsMadeTotal) return;
    setState(() {
      _isLoadingMoreCardsMade = true;
    });
    try {
      final result = await UserService.getCardsMadeLeaderboard(
        _timeFrame,
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: _cardsMadeEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _cardsMadeEntries = [..._cardsMadeEntries, ...newEntries];
          _isLoadingMoreCardsMade = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreCardsMade = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreCardsMade = false;
        });
      }
    }
  }

  void _onTimeFrameChanged(TimeFrame timeFrame) {
    setState(() {
      _timeFrame = timeFrame;
      _periodOffset = 0;
    });
    _loadCardsMade();
    _loadCardsLearned();
    _loadGraduated();
  }

  void _onLanguageSelectionChanged(List<String> selectedLanguages) {
    setState(() {
      _selectedLanguages = selectedLanguages;
    });
    _loadCardsMade();
    _loadCardsLearned();
    _loadGraduated();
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
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: 0,
        limit: _leaderboardInitialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _cardsLearnedEntries = result['entries'] as List<LeaderboardEntry>;
            _cardsLearnedTotal = result['total'] as int? ?? _cardsLearnedEntries.length;
            _isLoadingCardsLearned = false;
          });
        } else {
          setState(() {
            _cardsLearnedError = result['message'] as String? ?? AppLocalizations.of(context)!.leaderboardLeaderboardLoadFailed;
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

  Future<void> _loadMoreCardsLearned() async {
    if (_isLoadingMoreCardsLearned || _cardsLearnedEntries.length >= _cardsLearnedTotal) return;
    setState(() {
      _isLoadingMoreCardsLearned = true;
    });
    try {
      final result = await UserService.getCardsLearnedLeaderboard(
        _timeFrame,
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: _cardsLearnedEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _cardsLearnedEntries = [..._cardsLearnedEntries, ...newEntries];
          _isLoadingMoreCardsLearned = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreCardsLearned = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreCardsLearned = false;
        });
      }
    }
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
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: 0,
        limit: _leaderboardInitialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _graduatedEntries = result['entries'] as List<LeaderboardEntry>;
            _graduatedTotal = result['total'] as int? ?? _graduatedEntries.length;
            _isLoadingGraduated = false;
          });
        } else {
          setState(() {
            _graduatedError = result['message'] as String? ?? AppLocalizations.of(context)!.leaderboardLeaderboardLoadFailed;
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

  Future<void> _loadMoreGraduated() async {
    if (_isLoadingMoreGraduated || _graduatedEntries.length >= _graduatedTotal) return;
    setState(() {
      _isLoadingMoreGraduated = true;
    });
    try {
      final result = await UserService.getGraduatedLeaderboard(
        _timeFrame,
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _effectivePeriodOffset,
        offset: _graduatedEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _graduatedEntries = [..._graduatedEntries, ...newEntries];
          _isLoadingMoreGraduated = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreGraduated = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreGraduated = false;
        });
      }
    }
  }

  Future<void> _loadLanguageLearners({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingLanguageLearners = true;
      });
    }

    try {
      final result = await UserService.getAllUsersList(
        1,
        pageSize: _initialPageSize,
        offset: 0,
        limit: _initialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _languageLearnersEntries = result['entries'] as List<LeaderboardEntry>;
            _languageLearnersTotal = result['total'] as int? ?? _languageLearnersEntries.length;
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

  Future<void> _loadMoreLanguageLearners() async {
    if (_isLoadingMoreLanguageLearners || _languageLearnersEntries.length >= _languageLearnersTotal) return;
    setState(() {
      _isLoadingMoreLanguageLearners = true;
    });
    try {
      final result = await UserService.getAllUsersList(
        1,
        pageSize: _loadMorePageSize,
        offset: _languageLearnersEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _languageLearnersEntries = [..._languageLearnersEntries, ...newEntries];
          _isLoadingMoreLanguageLearners = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreLanguageLearners = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreLanguageLearners = false;
        });
      }
    }
  }

  Future<void> _loadFriends({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingFriends = true;
      });
    }

    try {
      final result = await UserRelationshipService.fetchMyFriendsList(
        page: 1,
        pageSize: _initialPageSize,
        offset: 0,
        limit: _initialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _friendsEntries = result['entries'] as List<LeaderboardEntry>;
            _friendsTotal = result['total'] as int? ?? _friendsEntries.length;
            _isLoadingFriends = false;
          });
        } else {
          setState(() {
            _isLoadingFriends = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingFriends = false;
        });
      }
    }
  }

  Future<void> _loadMoreFriends() async {
    if (_isLoadingMoreFriends || _friendsEntries.length >= _friendsTotal) return;
    setState(() {
      _isLoadingMoreFriends = true;
    });
    try {
      final result = await UserRelationshipService.fetchMyFriendsList(
        page: 1,
        pageSize: _loadMorePageSize,
        offset: _friendsEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _friendsEntries = [..._friendsEntries, ...newEntries];
          _isLoadingMoreFriends = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreFriends = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingMoreFriends = false;
        });
      }
    }
  }

  bool _entryMatchesSearch(LeaderboardEntry entry, String query) {
    if (query.isEmpty) return true;
    final username = entry.user.username.toLowerCase();
    final fullName = (entry.user.fullName ?? '').toLowerCase();
    return username.contains(query) || fullName.contains(query);
  }

  void _openUserProfile(LeaderboardEntry entry) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) {
      AppSnackbar.showError(context, AppLocalizations.of(context)!.leaderboardPleaseLogInToViewProfiles);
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

  ScrollController? _activeScrollControllerForTab(int tabIndex) {
    return _tabController.index == tabIndex ? widget.scrollController : null;
  }

  /// Used by extensions in part files (extensions cannot call [setState]).
  void _mutateState(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    // Handle errors (show retry if all three leaderboards failed)
    final hasError = _cardsMadeError != null &&
        _cardsLearnedError != null &&
        _graduatedError != null;
    if (hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                AppLocalizations.of(context)!.leaderboardErrorLoadingLeaderboards,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _cardsMadeError ??
                    _cardsLearnedError ??
                    _graduatedError ??
                    AppLocalizations.of(context)!.leaderboardUnknownError,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  _loadCardsMade(showLoading: true);
                  _loadCardsLearned(showLoading: true);
                  _loadGraduated(showLoading: true);
                },
                child: Text(AppLocalizations.of(context)!.commonRetry),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom > 0
              ? MediaQuery.of(context).viewInsets.bottom + 8
              : 0,
        ),
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              labelColor: Theme.of(context).colorScheme.primary,
              unselectedLabelColor:
                  Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              tabs: [
                Tab(text: AppLocalizations.of(context)!.communityLeaderboardsTab),
                Tab(text: AppLocalizations.of(context)!.communityFriendsTitle),
                const Tab(text: 'Topic Decks'),
              ],
            ),
            Expanded(
              child: AppRefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    _loadCardsMade(),
                    _loadCardsLearned(),
                    _loadGraduated(),
                    _loadLanguageLearners(),
                    _loadFriends(),
                  ]);
                },
                child: IndexedStack(
                  index: _tabController.index,
                  children: [
                    _buildLeaderboardsTab(),
                    _buildFriendsTab(),
                    _buildCommunityDecksTab(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
