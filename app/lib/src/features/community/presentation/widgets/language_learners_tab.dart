import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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

class LanguageLearnersTab extends StatefulWidget {
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when at top shrinks the sheet.
  final ScrollController? scrollController;
  /// When set, free users see a premium CTA below rankings; tapping the button calls this (e.g. close sheet and open premium drawer).
  final VoidCallback? onOpenPremiumDrawer;

  const LanguageLearnersTab({super.key, this.scrollController, this.onOpenPremiumDrawer});

  @override
  State<LanguageLearnersTab> createState() => _LanguageLearnersTabState();
}

class _LanguageLearnersTabState extends State<LanguageLearnersTab> with AutomaticKeepAliveClientMixin {
  // Shared filters
  TimeFrame _timeFrame = TimeFrame.week;
  List<String> _selectedLanguages = []; // Empty means all languages

  // Leaderboard sections: initial 3, then "show more" loads 5 at a time
  static const int _initialPageSize = 3;
  static const int _loadMorePageSize = 5;

  // Cards Made section state
  List<LeaderboardEntry> _cardsMadeEntries = [];
  int _cardsMadeTotal = 0;
  bool _isLoadingCardsMade = true;
  bool _isLoadingMoreCardsMade = false;
  String? _cardsMadeError;

  // Words Learned section state
  List<LeaderboardEntry> _wordsLearnedEntries = [];
  int _wordsLearnedTotal = 0;
  bool _isLoadingWordsLearned = true;
  bool _isLoadingMoreWordsLearned = false;
  String? _wordsLearnedError;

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

  /// Which of the 4 rankings is shown: 0=Created, 1=Learning, 2=Graduated, 3=Words
  int _selectedRankingIndex = 0;

  /// Period offset: 0 = current week/month/year, -1 = previous, -2 = two ago, etc.
  int _periodOffset = 0;

  /// Earliest period start (inclusive). No "Previous" when that would go before this.
  static final DateTime _earliestPeriodStart = DateTime.utc(2025, 1, 1);

  @override
  void initState() {
    super.initState();
    _loadCardsMade(showLoading: true);
    _loadWordsLearned(showLoading: true);
    _loadCardsLearned(showLoading: true);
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
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _periodOffset,
        offset: 0,
        limit: _initialPageSize,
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
        periodOffset: _periodOffset,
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
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _periodOffset,
        offset: 0,
        limit: _initialPageSize,
      );

      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _wordsLearnedEntries = result['entries'] as List<LeaderboardEntry>;
            _wordsLearnedTotal = result['total'] as int? ?? _wordsLearnedEntries.length;
            _isLoadingWordsLearned = false;
          });
        } else {
          setState(() {
            _wordsLearnedError = result['message'] as String? ?? AppLocalizations.of(context)!.leaderboardLeaderboardLoadFailed;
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

  Future<void> _loadMoreWordsLearned() async {
    if (_isLoadingMoreWordsLearned || _wordsLearnedEntries.length >= _wordsLearnedTotal) return;
    setState(() {
      _isLoadingMoreWordsLearned = true;
    });
    try {
      final result = await UserService.getWordsLearnedLeaderboard(
        _timeFrame,
        1,
        languageCodes: _selectedLanguages.isEmpty ? null : _selectedLanguages,
        periodOffset: _periodOffset,
        offset: _wordsLearnedEntries.length,
        limit: _loadMorePageSize,
      );
      if (mounted && result['success'] == true) {
        final newEntries = result['entries'] as List<LeaderboardEntry>;
        setState(() {
          _wordsLearnedEntries = [..._wordsLearnedEntries, ...newEntries];
          _isLoadingMoreWordsLearned = false;
        });
      } else if (mounted) {
        setState(() {
          _isLoadingMoreWordsLearned = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreWordsLearned = false;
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
    _loadWordsLearned();
    _loadCardsLearned();
    _loadGraduated();
  }

  void _onLanguageSelectionChanged(List<String> selectedLanguages) {
    setState(() {
      _selectedLanguages = selectedLanguages;
    });
    _loadCardsMade();
    _loadWordsLearned();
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
        periodOffset: _periodOffset,
        offset: 0,
        limit: _initialPageSize,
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
        periodOffset: _periodOffset,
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
        periodOffset: _periodOffset,
        offset: 0,
        limit: _initialPageSize,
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
        periodOffset: _periodOffset,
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
          const SizedBox(width: 2),
          _buildRankingButton(3, Icons.abc, AppLocalizations.of(context)!.leaderboardLeaderboardWords),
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
      initialVisibleCount: _initialPageSize,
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

  Widget _buildWordsLearnedSection() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _rankingCardMinHeight),
      child: SectionCard<LeaderboardEntry>(
      title: AppLocalizations.of(context)!.leaderboardLeaderboardWords,
      titleIcon: Icons.abc,
      items: _wordsLearnedEntries,
      isLoading: _isLoadingWordsLearned,
      initialVisibleCount: _initialPageSize,
      total: _wordsLearnedTotal,
      onLoadMore: _loadMoreWordsLearned,
      isLoadingMore: _isLoadingMoreWordsLearned,
      bottomMargin: 2,
      itemBuilder: (context, entry, index) {
        return UserLeaderboardItem(
          entry: entry,
          countLabel: AppLocalizations.of(context)!.leaderboardCountLabelWords,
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
      initialVisibleCount: _initialPageSize,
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
      initialVisibleCount: _initialPageSize,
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

  /// Returns period start (and end for closed periods) in UTC for display.
  /// Matches backend get_time_frame_range logic (Monday-based week).
  (DateTime start, DateTime? end) _periodRangeForOffset(int periodOffset) {
    final now = DateTime.now().toUtc();
    if (periodOffset > 0) return (now, null);
    switch (_timeFrame) {
      case TimeFrame.week:
        final daysSinceMonday = now.weekday - 1; // Dart: Monday=1
        final thisMonday = DateTime.utc(
          now.year,
          now.month,
          now.day,
        ).subtract(Duration(days: daysSinceMonday));
        if (periodOffset == 0) return (thisMonday, now);
        final start = thisMonday.add(Duration(days: periodOffset * 7));
        final end = thisMonday.add(Duration(days: (periodOffset + 1) * 7));
        return (start, end);
      case TimeFrame.month:
        final firstThisMonth = DateTime.utc(now.year, now.month, 1);
        if (periodOffset == 0) return (firstThisMonth, now);
        int year = now.year, month = now.month;
        for (var i = 0; i < periodOffset.abs(); i++) {
          month--;
          if (month < 1) {
            month += 12;
            year--;
          }
        }
        final start = DateTime.utc(year, month, 1);
        var endMonth = month + 1, endYear = year;
        if (endMonth > 12) {
          endMonth = 1;
          endYear++;
        }
        return (start, DateTime.utc(endYear, endMonth, 1));
      case TimeFrame.year:
        final firstThisYear = DateTime.utc(now.year, 1, 1);
        if (periodOffset == 0) return (firstThisYear, now);
        final y = now.year + periodOffset;
        return (DateTime.utc(y, 1, 1), DateTime.utc(y + 1, 1, 1));
    }
  }

  /// Period label for center: "16/02–22/02" (week), "January" (month), "2026" (year).
  String _periodLabel() {
    final (start, end) = _periodRangeForOffset(_periodOffset);
    final locale = Localizations.localeOf(context);
    final localeString = locale.countryCode != null && locale.countryCode!.isNotEmpty
        ? '${locale.languageCode}_${locale.countryCode}'
        : locale.languageCode;
    switch (_timeFrame) {
      case TimeFrame.week:
        final fmt = DateFormat('dd/MM', localeString);
        // Always show full week Monday–Sunday (for current week end is "now", but we want 08/03 not today)
        final sunday = start.add(const Duration(days: 6));
        return '${fmt.format(start)}–${fmt.format(sunday)}';
      case TimeFrame.month:
        return DateFormat('MMMM', localeString).format(start);
      case TimeFrame.year:
        return DateFormat('y').format(start);
    }
  }

  /// True if one more "Previous" would go before _earliestPeriodStart.
  bool get _cannotGoEarlier {
    final (start, _) = _periodRangeForOffset(_periodOffset - 1);
    return start.isBefore(_earliestPeriodStart);
  }

  Widget _buildPeriodNavRow() {
    final l10n = AppLocalizations.of(context)!;
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
    );
    final mutedColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
    const iconSize = 14.0;
    final canGoEarlier = !_cannotGoEarlier;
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
                        _loadWordsLearned();
                        _loadCardsLearned();
                        _loadGraduated();
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: mutedColor,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left, size: iconSize, color: mutedColor),
                    const SizedBox(width: 2),
                    Text(l10n.leaderboardPrevious, style: mutedStyle),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                _periodLabel(),
                style: mutedStyle,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _periodOffset < 0
                  ? TextButton(
                      onPressed: () {
                        setState(() {
                          _periodOffset += 1;
                        });
                        _loadCardsMade();
                        _loadWordsLearned();
                        _loadCardsLearned();
                        _loadGraduated();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: mutedColor,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.leaderboardNext, style: mutedStyle),
                          const SizedBox(width: 2),
                          Icon(Icons.chevron_right, size: iconSize, color: mutedColor),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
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

  Widget _buildLanguageLearnersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(AppLocalizations.of(context)!.leaderboardLanguageLearnersTitle, Icons.people_outline),
        SectionCard<LeaderboardEntry>(
          title: AppLocalizations.of(context)!.leaderboardLanguageLearnersTitle,
          titleIcon: Icons.people_outline,
          items: _languageLearnersEntries,
          isLoading: _isLoadingLanguageLearners,
          initialVisibleCount: _initialPageSize,
          total: _languageLearnersTotal,
          onLoadMore: _loadMoreLanguageLearners,
          isLoadingMore: _isLoadingMoreLanguageLearners,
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

    // Handle errors (show retry if all four leaderboards failed)
    final hasError = _cardsMadeError != null &&
        _wordsLearnedError != null &&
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
                    _wordsLearnedError ??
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
                  _loadWordsLearned(showLoading: true);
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

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadCardsMade(),
          _loadWordsLearned(),
          _loadCardsLearned(),
          _loadGraduated(),
          _loadLanguageLearners(),
        ]);
      },
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
        children: [
          //_buildSectionTitle(AppLocalizations.of(context)!.leaderboardRankingsTitle, Icons.leaderboard_outlined),
          const SizedBox(height: 15),
          _buildFiltersSection(),
          const SizedBox(height: 5),
          // Show only the selected ranking
          if (_selectedRankingIndex == 0) _buildCardsMadeSection(),
          if (_selectedRankingIndex == 1) _buildCardsLearnedSection(),
          if (_selectedRankingIndex == 2) _buildGraduatedSection(),
          if (_selectedRankingIndex == 3) _buildWordsLearnedSection(),
          _buildPeriodNavRow(),
          const SizedBox(height: 10),
          _buildPremiumTrophiesCta(),
          _buildLanguageLearnersSection(),
        ],
      ),
    );
  }
}
