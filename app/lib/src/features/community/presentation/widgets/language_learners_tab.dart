import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/section_card.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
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

  Widget _buildUserSearchField({
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      style: Theme.of(context).textTheme.bodySmall,
      decoration: InputDecoration(
        hintText: 'Search',
        isDense: true,
        isCollapsed: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 8,
        ),
      ),
      textCapitalization: TextCapitalization.none,
      autocorrect: false,
    );
  }

  Widget _buildSectionHeaderWithInlineSearch({
    required String title,
    required IconData icon,
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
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
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 170,
            child: _buildUserSearchField(
              controller: controller,
              focusNode: focusNode,
            ),
          ),
        ],
      ),
    );
  }

  /// Small ranking toggle button, same style as profile section buttons.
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
    final l10n = AppLocalizations.of(context)!;
    final languagesProvider = Provider.of<LanguagesProvider>(context);
    final languages = languagesProvider.languages;
    final allLanguageCodes = languages.map((l) => l.code).toSet();
    final allSelected = _selectedLanguages.isEmpty ||
        (_selectedLanguages.length == allLanguageCodes.length &&
            allLanguageCodes.every((code) => _selectedLanguages.contains(code)));
    final singleLanguageSelected = _selectedLanguages.length == 1;
    final selectedLanguageCode = singleLanguageSelected ? _selectedLanguages.first : null;
    // Use empty string for "All languages" so PopupMenuButton invokes onSelected (null is often not called)
    const String kAllLanguagesValue = '';
    final dropdownValue = allSelected ? kAllLanguagesValue : selectedLanguageCode;

    final sortedLanguages = List<Language>.from(languages)
      ..sort((a, b) =>
          getLanguageDisplayName(context, a).compareTo(getLanguageDisplayName(context, b)));

    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 0.0),
      child: Row(
        children: [
          TimeFrameSelector(
            selectedTimeFrame: _timeFrame,
            onTimeFrameChanged: _onTimeFrameChanged,
          ),
          const SizedBox(width: 8),
          // Language filter: collapsed = icon/flag only + dropdown arrow; expanded menu = full width (flag + name)
          SizedBox(
            width: 60,
            child: languagesProvider.isLoading
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : PopupMenuButton<String>(
                    tooltip: l10n.leaderboardFilterTooltip,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 220),
                    offset: const Offset(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          (dropdownValue == kAllLanguagesValue || dropdownValue == null)
                              ? Icon(
                                  Icons.public,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: FittedBox(
                                      fit: BoxFit.contain,
                                      child: LanguageFlagWidget(
                                        languageCode: dropdownValue,
                                        size: 40,
                                      ),
                                    ),
                                  ),
                                ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_drop_down,
                            size: 16,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (BuildContext context) => [
                      PopupMenuItem<String>(
                        value: kAllLanguagesValue,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.public,
                              size: 20,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                l10n.leaderboardFilterAllLanguages,
                                style: Theme.of(context).textTheme.bodyMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ...sortedLanguages.map(
                        (lang) => PopupMenuItem<String>(
                          value: lang.code,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LanguageFlagWidget(
                                languageCode: lang.code,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  getLanguageDisplayName(context, lang),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    onSelected: (String code) {
                      if (code == kAllLanguagesValue) {
                        _onLanguageSelectionChanged([]);
                      } else {
                        _onLanguageSelectionChanged([code]);
                      }
                    },
                  ),
          ),
          const Spacer(),
          _buildRankingButton(0, Icons.edit_outlined, AppLocalizations.of(context)!.leaderboardLeaderboardCreated),
          const SizedBox(width: 2),
          _buildRankingButton(1, Icons.menu_book, AppLocalizations.of(context)!.leaderboardLeaderboardLearning),
          const SizedBox(width: 2),
          _buildRankingButton(2, Icons.school, AppLocalizations.of(context)!.leaderboardLeaderboardGraduated),
        ],
      ),
    );
  }

  /// Minimum height for ranking card so it doesn't jump when showing 0–2 users (height of 3 user rows).
  static const double _rankingCardMinHeight = 225;

  Widget _buildCardsMadeSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _rankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardCreated,
      titleIcon: Icons.edit_outlined,
      items: _cardsMadeEntries,
      isLoading: _isLoadingCardsMade,
      initialVisibleCount: _leaderboardInitialPageSize,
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
      constraints: const BoxConstraints(minHeight: _rankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardLearning,
      titleIcon: Icons.menu_book,
      items: _cardsLearnedEntries,
      isLoading: _isLoadingCardsLearned,
      initialVisibleCount: _leaderboardInitialPageSize,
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
      constraints: const BoxConstraints(minHeight: _rankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardGraduated,
      titleIcon: Icons.school,
      items: _graduatedEntries,
      isLoading: _isLoadingGraduated,
      initialVisibleCount: _leaderboardInitialPageSize,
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

  Widget _buildPeriodNavRow() {
    if (_periodOffset < _minPeriodOffset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _periodOffset = _minPeriodOffset);
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
    );
    final mutedColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
    const iconSize = 14.0;
    final canGoEarlier = !languageLearnersCannotGoEarlier(
      _timeFrame,
      _periodOffset,
      DateTime.now().toUtc(),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 2.0, bottom: 2.0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: canGoEarlier
                    ? () {
                        setState(() {
                          _periodOffset -= 1;
                        });
                        _loadCardsMade();
                        _loadCardsLearned();
                        _loadGraduated();
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: canGoEarlier
                      ? mutedColor
                      : mutedColor.withValues(alpha: 0.35),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chevron_left,
                      size: iconSize,
                      color: canGoEarlier
                          ? mutedColor
                          : mutedColor.withValues(alpha: 0.35),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      l10n.leaderboardPrevious,
                      style: canGoEarlier
                          ? mutedStyle
                          : mutedStyle?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.35),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                languageLearnersPeriodLabel(_timeFrame, _effectivePeriodOffset, context),
                style: mutedStyle,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _periodOffset < 0
                    ? () {
                        setState(() {
                          _periodOffset += 1;
                        });
                        _loadCardsMade();
                        _loadCardsLearned();
                        _loadGraduated();
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: _periodOffset < 0
                      ? mutedColor
                      : mutedColor.withValues(alpha: 0.35),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.leaderboardNext,
                      style: _periodOffset < 0
                          ? mutedStyle
                          : mutedStyle?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.35),
                            ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right,
                      size: iconSize,
                      color: _periodOffset < 0
                          ? mutedColor
                          : mutedColor.withValues(alpha: 0.35),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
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
            initialVisibleCount: _initialPageSize,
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
          initialVisibleCount: _initialPageSize,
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

  ScrollController? _activeScrollControllerForTab(int tabIndex) {
    return _tabController.index == tabIndex ? widget.scrollController : null;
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
              child: RefreshIndicator(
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
