import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/section_card.dart';
import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_leaderboard_item.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/compact_search_field.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab_period.dart';
import 'package:archipelago/src/features/community/presentation/widgets/ranking_pages.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';

part 'community_filters_panel.dart';
part 'community_leaderboards_tab.dart';
part 'community_friends_tab.dart';
part 'community_decks_tab.dart';

/// Which of Symbols and Rules [learning] has beside Words and Phrases, for a learner whose native language
/// is [native] (a course belongs to a language pair).
typedef RankingSubjectsCheck = Future<Set<StudyMode>> Function(String? native, String learning);

Future<Set<StudyMode>> _rankingSubjectsOf(String? native, String learning) async {
  final answers = await Future.wait([
    const SymbolsService().hasSymbols(learningLanguage: learning),
    if (native != null && native.isNotEmpty)
      const CourseService().hasCourse(nativeLanguage: native, learningLanguage: learning),
  ]);
  return {
    if (answers[0]) StudyMode.symbols,
    if (answers.length > 1 && answers[1]) StudyMode.theory,
  };
}

class CommunityDrawerTab extends StatefulWidget {
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when at top shrinks the sheet.
  final ScrollController? scrollController;

  /// What a language has to rank beside Words and Phrases; the app's own checks unless a test gives one.
  final RankingSubjectsCheck subjectsOf;

  const CommunityDrawerTab({super.key, this.scrollController, this.subjectsOf = _rankingSubjectsOf});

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

  /// What the rankings count: Symbols, Words, Phrases or Rules. Starts as the app's mode.
  late StudyMode _subject;

  /// What each language picked in the filter has beside Words and Phrases, once the server answered.
  final Map<String, Set<StudyMode>> _languageSubjects = {};

  // The two rankings of the subject: learning and graduated.
  final RankingPages _learningWords = RankingPages('learning words');
  final RankingPages _graduated = RankingPages('graduated');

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

  final TextEditingController _friendsSearchController =
      TextEditingController();
  final FocusNode _friendsSearchFocusNode = FocusNode();
  final TextEditingController _languageLearnersSearchController =
      TextEditingController();
  final FocusNode _languageLearnersSearchFocusNode = FocusNode();
  late final TabController _tabController;

  /// Which ranking is shown: 0=Learning words, 1=Graduated words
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
    _subject = context.read<StudyModeProvider>().mode;
    _loadLearningWords(showLoading: true);
    _loadGraduated(showLoading: true);
    _loadLanguageLearners(showLoading: true);
    _loadFriends(showLoading: true);

    _friendsSearchController.addListener(() {
      setState(() {
        _friendsSearchQuery =
            _friendsSearchController.text.trim().toLowerCase();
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

  void _reloadRankings({bool showLoading = false}) {
    _loadLearningWords(showLoading: showLoading);
    _loadGraduated(showLoading: showLoading);
  }

  Future<Map<String, dynamic>> _fetchLearningWords(
          {required int offset, required int limit}) =>
      UserService.getLearningWordsLeaderboard(_timeFrame, 1,
          languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
          subject: _subject,
          periodOffset: _effectivePeriodOffset,
          offset: offset,
          limit: limit);

  Future<Map<String, dynamic>> _fetchGraduated(
          {required int offset, required int limit}) =>
      UserService.getGraduatedWordsLeaderboard(_timeFrame, 1,
          languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
          subject: _subject,
          periodOffset: _effectivePeriodOffset,
          offset: offset,
          limit: limit);

  Future<void> _loadLearningWords({bool showLoading = false}) =>
      _loadRanking(_learningWords, _fetchLearningWords, showLoading);

  Future<void> _loadGraduated({bool showLoading = false}) =>
      _loadRanking(_graduated, _fetchGraduated, showLoading);

  Future<void> _loadRanking(
          RankingPages list, RankingFetch fetch, bool showLoading) =>
      list.reload(fetch,
          limit: _leaderboardInitialPageSize,
          showLoading: showLoading,
          update: setState,
          alive: () => mounted,
          failedMessage: () =>
              AppLocalizations.of(context)!.leaderboardLeaderboardLoadFailed);

  Future<void> _loadMoreLearningWords() =>
      _learningWords.loadMore(_fetchLearningWords,
          limit: _loadMorePageSize, update: setState, alive: () => mounted);

  Future<void> _loadMoreGraduated() => _graduated.loadMore(_fetchGraduated,
      limit: _loadMorePageSize, update: setState, alive: () => mounted);

  void _onTimeFrameChanged(TimeFrame timeFrame) {
    setState(() {
      _timeFrame = timeFrame;
      _periodOffset = 0;
    });
    _reloadRankings();
  }

  void _onLanguageSelectionChanged(List<String> selectedLanguages) {
    setState(() {
      _selectedLanguages = selectedLanguages;
      // A subject the language is known not to have: back to Words, which every language has.
      if (!_subjects.contains(_subject)) _subject = StudyMode.vocabulary;
    });
    _reloadRankings();
    if (selectedLanguages.length == 1) _askSubjects(selectedLanguages.first);
  }

  /// The subjects to pick from: all of them across all languages; for one language Words, Phrases
  /// and what that language has (until the server answers, what the learner's own pair is known to have).
  List<StudyMode> get _subjects {
    if (_selectedLanguages.length != 1) return StudyMode.values;
    final language = _selectedLanguages.first;
    final known = _languageSubjects[language];
    if (known != null) {
      return [
        for (final mode in StudyMode.values)
          if (mode.cardKind != null || known.contains(mode)) mode,
      ];
    }
    // Read without listening (this runs while building too): the answer for the language follows.
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (user != null && user.langLearning?.toLowerCase() == language.toLowerCase()) {
      return Provider.of<StudyModeProvider>(context, listen: false).modes;
    }
    return const [StudyMode.vocabulary, StudyMode.phrases];
  }

  /// Asks once what [language] has beside Words and Phrases; a failed ask leaves it unknown.
  Future<void> _askSubjects(String language) async {
    if (_languageSubjects.containsKey(language)) return;
    final native = context.read<AuthProvider>().currentUser?.langNative;
    try {
      final has = await widget.subjectsOf(native, language);
      if (!mounted) return;
      var reload = false;
      setState(() {
        _languageSubjects[language] = has;
        if (!_subjects.contains(_subject)) {
          _subject = StudyMode.vocabulary;
          reload = true;
        }
      });
      if (reload) _reloadRankings();
    } catch (_) {
      // Unknown stays unknown: the switch keeps what it showed.
    }
  }

  void _onSubjectChanged(StudyMode subject) {
    if (subject == _subject) return;
    setState(() => _subject = subject);
    _reloadRankings(showLoading: true);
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
            _languageLearnersEntries =
                result['entries'] as List<LeaderboardEntry>;
            _languageLearnersTotal =
                result['total'] as int? ?? _languageLearnersEntries.length;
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
    if (_isLoadingMoreLanguageLearners ||
        _languageLearnersEntries.length >= _languageLearnersTotal) {
      return;
    }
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
        setState(() => _languageLearnersEntries = [
              ..._languageLearnersEntries,
              ...newEntries
            ]);
      }
    } catch (_) {
      // A page that fails leaves the list as it was; scrolling again retries.
    } finally {
      if (mounted) setState(() => _isLoadingMoreLanguageLearners = false);
    }
  }

  Future<void> _loadFriends({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _isLoadingFriends = true;
      });
    }

    try {
      final page = await UserRelationshipService.friends(
          offset: 0, limit: _initialPageSize);
      if (mounted) {
        setState(() {
          _friendsEntries = page.entries;
          _friendsTotal = page.total;
          _isLoadingFriends = false;
        });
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
    if (_isLoadingMoreFriends || _friendsEntries.length >= _friendsTotal) {
      return;
    }
    setState(() {
      _isLoadingMoreFriends = true;
    });
    try {
      final page = await UserRelationshipService.friends(
        offset: _friendsEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted) {
        setState(() => _friendsEntries = [..._friendsEntries, ...page.entries]);
      }
    } catch (_) {
      // A page that fails leaves the list as it was; scrolling again retries.
    } finally {
      if (mounted) setState(() => _isLoadingMoreFriends = false);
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
      AppSnackbar.showError(context,
          AppLocalizations.of(context)!.leaderboardPleaseLogInToViewProfiles);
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
    final hasError = _learningWords.error != null && _graduated.error != null;
    if (hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                AppLocalizations.of(context)!
                    .leaderboardErrorLoadingLeaderboards,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _learningWords.error ??
                    _graduated.error ??
                    AppLocalizations.of(context)!.leaderboardUnknownError,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  _reloadRankings(showLoading: true);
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
              unselectedLabelColor: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              tabs: [
                Tab(
                    text:
                        AppLocalizations.of(context)!.communityLeaderboardsTab),
                Tab(text: AppLocalizations.of(context)!.communityFriendsTitle),
                const Tab(text: 'Topic Decks'),
              ],
            ),
            Expanded(
              child: AppRefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    _loadLearningWords(),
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
