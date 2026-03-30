import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog_tab.dart';
import 'package:archipelago/src/common_widgets/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

class LearnScreen extends StatefulWidget {
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  final void Function()? onNavigateToProfile;
  final int? singleConceptLessonRequestId;
  final int singleConceptLessonRequestKey;
  final VoidCallback? onSingleConceptLessonRequestConsumed;

  const LearnScreen({
    super.key,
    this.isCurrentTab = true,
    this.onNavigateToProfile,
    this.singleConceptLessonRequestId,
    this.singleConceptLessonRequestKey = 0,
    this.onSingleConceptLessonRequestConsumed,
  });

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen>
    with SingleTickerProviderStateMixin {
  late final LearnController _controller;
  List<Topic> _topics = [];
  bool _isLoadingTopics = false;
  Map<String, dynamic> Function()? _getCurrentWidgetSettings;
  Set<int>? _previousTopicIds;

  // Leitner distribution state
  LeitnerDistribution? _leitnerDistribution;
  bool _isLoadingLeitner = false;
  /// When Leitner load completes while not mounted (e.g. after login on Profile), store result here so we show it instantly when user opens Learn tab.
  LeitnerDistribution? _pendingLeitnerDistribution;
  /// Set when load completed (success or error) while unmounted; in build we clear spinner and apply _pendingLeitnerDistribution if set.
  bool _leitnerLoadCompletedWhileUnmounted = false;
  bool _isInitializingController = false;
  List<Language> _languages = [];
  bool _hasPerformedInitialLoad = false;
  bool _hasSignalledSplashReady = false;

  // Track previous user/languages to detect when learning language is changed in settings
  int? _previousUserId;
  String? _previousLangNative;
  String? _previousLangLearning;
  Timer? _searchLeitnerDebounceTimer;
  int _lastHandledSingleConceptLessonKey = -1;
  bool _isStartingSingleConceptLesson = false;

  late final TabController _tabController;
  int _learnTutorialRunId = 0;
  int _grammarTutorialRunId = 0;
  bool _pendingForceCardsTabSwitch = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = LearnController(authProvider);
    _controller.addListener(_onControllerChanged);

    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    authProvider.addListener(_onAuthChanged);

    final user = authProvider.currentUser;
    _previousUserId = user?.id;
    _previousLangNative = user?.langNative;
    _previousLangLearning = user?.langLearning;

    // Defer _loadTopics, _loadLanguages, _initializeController until tab is first shown (see build()).
    if (authProvider.isInitializing) {
      authProvider.addListener(_onAuthInitialized);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthInitialized);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _searchLeitnerDebounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onTabChanged() {
    if (!mounted) return;
    // Once we are on the forced Cards tab, allow future switches.
    if (_tabController.index == 0) {
      _pendingForceCardsTabSwitch = false;
    }
    setState(() {});
  }

  void _onInfoPressed() {
    if (_tabController.index == 0) {
      setState(() => _learnTutorialRunId++);
    } else {
      setState(() => _grammarTutorialRunId++);
    }
  }

  void _onAuthInitialized() {
    if (!_hasPerformedInitialLoad) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isInitializing) {
      authProvider.removeListener(_onAuthInitialized);
      _initializeController();
    }
  }

  /// Call when initial load (controller + Leitner) is done so splash can dismiss. Only signals once per cold start.
  void _maybeSignalInitialPageReady() {
    if (_hasSignalledSplashReady || !mounted) return;
    if (!widget.isCurrentTab || _controller.currentUser == null) return;
    if (_isInitializingController || _isLoadingLeitner) return;
    _hasSignalledSplashReady = true;
    Provider.of<SplashHoldProvider>(context, listen: false).setInitialPageReady(true);
  }

  void _onAuthChanged() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;

    if (authProvider.isLoggedIn) {
      await _controller.refreshUser();
      // Only init when we have no lesson data yet (avoids 2nd/3rd init when auth notifies again on restart)
      if (_controller.concepts.isEmpty && _controller.totalConceptsCount == 0) {
        _initializeController();
      }

      // When same user changes native/learning language in settings, full refresh so Leitner + counters update.
      // Run even when Learn tab is not visible (user changed language from Profile); data will be ready when they open Learn.
      final sameUser = currentUserId != null && currentUserId == _previousUserId;
      final languagesChanged = sameUser &&
          (currentUser?.langNative != _previousLangNative ||
              currentUser?.langLearning != _previousLangLearning);
      if (sameUser && languagesChanged && mounted) {
        setState(() {
          _isLoadingLeitner = true;
          // Keep _leitnerDistribution so the card stays the same until new data is loaded
        });
        await _handleRefresh();
      }
    } else {
      // User logged out - clear Leitner distribution and allow re-init on next login
      if (mounted) {
        setState(() {
          _leitnerDistribution = null;
          _isLoadingLeitner = false;
          _isInitializingController = false;
        });
      }
    }

    _previousUserId = currentUserId;
    _previousLangNative = currentUser?.langNative;
    _previousLangLearning = currentUser?.langLearning;
  }

  Future<void> _tryHandleSingleConceptLessonRequest() async {
    if (!widget.isCurrentTab) return;
    if (_isStartingSingleConceptLesson) return;
    if (widget.singleConceptLessonRequestId == null) return;
    if (widget.singleConceptLessonRequestKey == _lastHandledSingleConceptLessonKey) return;

    _lastHandledSingleConceptLessonKey = widget.singleConceptLessonRequestKey;
    _isStartingSingleConceptLesson = true;
    widget.onSingleConceptLessonRequestConsumed?.call();

    final started = await _controller.generateSingleConceptLesson(
      conceptId: widget.singleConceptLessonRequestId!,
    );
    if (started) {
      _controller.startLesson();
    }
    _isStartingSingleConceptLesson = false;
  }

  void _initializeController() {
    if (_isInitializingController) return;
    _isInitializingController = true;

    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    final shouldLoadLeitner = user != null &&
        learningLanguage != null &&
        learningLanguage.isNotEmpty;
    if (shouldLoadLeitner && mounted && widget.isCurrentTab) {
      setState(() {
        _isLoadingLeitner = true;
      });
      _loadLeitnerDistribution();
    }
    _controller.initialize().whenComplete(() {
      if (mounted) {
        setState(() {
          _isInitializingController = false;
        });
        _maybeSignalInitialPageReady();
      }
    });
  }

  Future<void> _handleRefresh() async {
    // Get current widget settings if available, otherwise use controller's current state
    // Refresh uses current filter state (including Leitner bins and learning status)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Also refresh Leitner distribution when refreshing (with current filters)
    await _loadLeitnerDistribution();
  }

  Future<void> _handleConfigUpdated() async {
    // Reload user data from SharedPreferences to get updated Leitner config
    await _controller.refreshUser();
    // Refresh Leitner distribution with new config
    await _loadLeitnerDistribution();
    // Refresh lesson counts and next lesson (due cards count may have changed after SRS recomputation)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Trigger UI update
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleFinishLesson() async {
    // Finish the lesson (shows report card and starts DB update)
    await _controller.finishLesson();
    // Note: We don't refresh data here - we wait until user clicks "Done" on report card
    // This ensures the report card stays visible and data is refreshed after dismissal
  }

  Future<void> _handleReportCardDone() async {
    await _controller.waitForDbUpdate();

    _controller.dismissReportCard();

    // Do not call authProvider.refreshUser() here: it would notify and trigger
    // _onAuthChanged -> _initializeController(), starting a second loadNewCards()
    // that races with the single refresh() below.
    await _controller.refreshUser();
    await _loadLeitnerDistribution();
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }

    // Single setState at the end to reduce "reloading multiple times" feeling
    if (mounted) {
      setState(() {});
    }
  }

  void _loadTopics(TopicsProvider topicsProvider) {
    setState(() {
      _isLoadingTopics = topicsProvider.isLoading;
      _topics = topicsProvider.topics;
    });

    // Only apply "all topics" when provider has finished loading. Otherwise on
    // logout→login we'd see the first notify (loading=true, topics=old public list)
    // and set selection to public-only; then when the full list arrives we'd preserve that.
    if (topicsProvider.isLoading) return;

    if (_topics.isEmpty) return;

    final allTopicIds = _topics.map((t) => t.id).toSet();
    if (_controller.selectedTopicIds.isEmpty) {
      _controller.batchUpdateFilters(topicIds: allTopicIds);
      return;
    }
    // Add any new topics if user currently has "all" selected (so new topics stay enabled)
    final currentSelected = _controller.selectedTopicIds;
    final allCurrentlySelected = currentSelected.length >= allTopicIds.length &&
        allTopicIds.every((id) => currentSelected.contains(id));
    if (allCurrentlySelected) {
      final newTopics = allTopicIds.difference(currentSelected);
      if (newTopics.isNotEmpty) {
        _controller.batchUpdateFilters(topicIds: currentSelected.union(newTopics));
      }
    }
  }

  void _loadLanguages(LanguagesProvider languagesProvider) {
    if (mounted) {
      setState(() {
        _languages = languagesProvider.languages;
      });
    }
  }
  
  void _onTopicsChanged() {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    _loadTopics(topicsProvider);
    // Only refresh when the set of available topic IDs actually changed (e.g. new topic followed),
    // not on first sync (avoids duplicate load with initialize() on app start) or when unchanged.
    final currentTopicIds = topicsProvider.topics.map((t) => t.id).toSet();
    if (_previousTopicIds != null && _previousTopicIds == currentTopicIds) {
      return;
    }
    final isFirstTopicSync = _previousTopicIds == null;
    _previousTopicIds = currentTopicIds;
    if (isFirstTopicSync) return; // Let initialize() handle first load; avoid second generate-exercises on restart
    // Only refresh Learn when this tab is current (avoids lessons/generate when user refreshed Topics tab)
    if (!widget.isCurrentTab) return;
    if (_controller.currentUser != null && !_controller.isLoading) {
      if (_controller.concepts.isNotEmpty || _controller.totalConceptsCount > 0) {
        _controller.refresh();
      }
    }
  }
  
  void _onLanguagesChanged() {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
  }

  void _handleSearchQueryChanged(String query) {
    _controller.setSearchQuery(query);
    _searchLeitnerDebounceTimer?.cancel();

    if (query.trim().isEmpty) {
      unawaited(_loadLeitnerDistribution());
      return;
    }

    _searchLeitnerDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_loadLeitnerDistribution());
    });
  }

  String? _learningStatusParamForPreview(Set<String> selected) {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    if (selected.isEmpty) return null;
    if (selected.length == allStatuses.length &&
        selected.containsAll(allStatuses) &&
        allStatuses.containsAll(selected)) {
      return null;
    }
    return (selected.toList()..sort()).join(',');
  }

  Future<({int filtered, int total})?> _fetchLearnCountPreview(
    PendingFilterSnapshot p,
  ) async {
    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return null;
    }

    final topicIds = p.topicIds.isEmpty ? null : p.topicIds.toList();
    final learningStatus = _learningStatusParamForPreview(p.learningStatus);
    final search =
        _controller.searchQuery.trim().isNotEmpty ? _controller.searchQuery.trim() : null;

    try {
      final cardsResult = await LearnService.getNewCards(
        userId: user.id,
        language: learningLanguage,
        nativeLanguage: user.langNative,
        maxN: 1,
        search: search,
        topicIds: topicIds,
        includeWithoutTopic: p.showLemmasWithoutTopic,
        hasImages: _controller.getEffectiveHasImages(),
        hasAudio: _controller.getEffectiveHasAudio(),
        isComplete: _controller.getEffectiveIsComplete(),
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: learningStatus,
        cardMode: 'auto',
        includeWithUserLemma: true,
        includeWithoutUserLemma: false,
      );

      if (cardsResult['success'] != true) return null;
      final filtered = cardsResult['filtered_concepts_count'] as int? ?? 0;
      final total = cardsResult['total_concepts_count'] as int? ?? 0;
      return (filtered: filtered, total: total);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadLeitnerDistribution() async {
    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      if (mounted) {
        setState(() {
          _leitnerDistribution = null;
          _isLoadingLeitner = false;
        });
        _maybeSignalInitialPageReady();
      }
      return;
    }

    // Store user ID to verify it hasn't changed during async call
    final userId = user.id;
    // Store old distribution to show while loading
    final oldDistribution = _leitnerDistribution;

    // Only show loading spinner if we don't have old content to show
    if (oldDistribution == null) {
      setState(() {
        _isLoadingLeitner = true;
      });
    }

    try {
      // Convert LearnController filters to StatisticsService format.
      // Pass bin and learning-status filters so chart and counts reflect current filter.
      final result = await StatisticsService.getLeitnerDistribution(
        userId: userId,
        languageCode: learningLanguage,
        topicIds: _controller.getEffectiveTopicIds(),
        includeWithoutTopic: _controller.showLemmasWithoutTopic,
        hasImages: _controller.getEffectiveHasImages(),
        hasAudio: _controller.getEffectiveHasAudio(),
        isComplete: _controller.getEffectiveIsComplete(),
        search: _controller.searchQuery.trim().isNotEmpty ? _controller.searchQuery.trim() : null,
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: _controller.getEffectiveLearningStatus(),
      );

      if (mounted) {
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          setState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
          return;
        }
        if (result['success'] == true) {
          final distribution = result['data'] as LeitnerDistribution;
          final maxBinFromData = distribution.distribution.isEmpty
              ? 10
              : distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
          final maxBin = maxBinFromData < 10 ? 10 : maxBinFromData;
          final binDataMap = <int, LeitnerBinData>{};
          for (final binData in distribution.distribution) {
            binDataMap[binData.bin] = binData;
          }
          final completeDistribution = <LeitnerBinData>[];
          for (int bin = 0; bin <= maxBin; bin++) {
            if (binDataMap.containsKey(bin)) {
              completeDistribution.add(binDataMap[bin]!);
            } else {
              completeDistribution.add(
                LeitnerBinData(
                  bin: bin,
                  count: 0,
                  countDue: 0,
                  countNotDue: 0,
                ),
              );
            }
          }
          final completeLeitnerDistribution = LeitnerDistribution(
            languageCode: distribution.languageCode,
            distribution: completeDistribution,
            newConceptsCount: distribution.newConceptsCount,
            firstNextReviewAt: distribution.firstNextReviewAt,
          );
          setState(() {
            _leitnerDistribution = completeLeitnerDistribution;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        } else {
          setState(() {
            if (oldDistribution == null) _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      } else {
        _leitnerLoadCompletedWhileUnmounted = true;
        if (result['success'] == true) {
          final distribution = result['data'] as LeitnerDistribution;
          final maxBinFromData = distribution.distribution.isEmpty
              ? 10
              : distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
          final maxBin = maxBinFromData < 10 ? 10 : maxBinFromData;
          final binDataMap = <int, LeitnerBinData>{};
          for (final binData in distribution.distribution) {
            binDataMap[binData.bin] = binData;
          }
          final completeDistribution = <LeitnerBinData>[];
          for (int bin = 0; bin <= maxBin; bin++) {
            if (binDataMap.containsKey(bin)) {
              completeDistribution.add(binDataMap[bin]!);
            } else {
              completeDistribution.add(
                LeitnerBinData(bin: bin, count: 0, countDue: 0, countNotDue: 0),
              );
            }
          }
          _pendingLeitnerDistribution = LeitnerDistribution(
            languageCode: distribution.languageCode,
            distribution: completeDistribution,
            newConceptsCount: distribution.newConceptsCount,
            firstNextReviewAt: distribution.firstNextReviewAt,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          setState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        } else {
          setState(() {
            if (oldDistribution == null) _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      } else {
        _leitnerLoadCompletedWhileUnmounted = true;
      }
    }
  }

  Future<void> _showFilterSheet() async {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);

    // When logged in, force a full refresh so we have own + public + borrowed topics.
    // Otherwise we may still have the pre-login public-only list and only those would be enabled.
    if (_controller.currentUser != null) {
      await topicsProvider.refresh();
      if (!mounted) return;
    }

    _loadTopics(topicsProvider);
    final currentTopics = topicsProvider.topics;

    if (currentTopics.isNotEmpty && _controller.selectedTopicIds.isEmpty) {
      final allTopicIds = currentTopics.map((t) => t.id).toSet();
      _controller.batchUpdateFilters(topicIds: allTopicIds);
    }

    if (!mounted) return;
    showFilterSheet(
      context: context,
      filterState: _controller,
      userId: _controller.currentUser?.id,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
      }) async {
        _controller.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
        );
        // Update counters after filters are applied - reload immediately to reflect filter changes
        if (_getCurrentWidgetSettings != null) {
          final settings = _getCurrentWidgetSettings!();
          await _controller.refresh(
            cardsToLearn: settings['cardsToLearn'] as int,
            cardMode: settings['cardMode'] as String,
          );
        } else {
          await _controller.refresh();
        }
        // Also reload Leitner distribution when filters change (with updated filters)
        await _loadLeitnerDistribution();
      },
      topics: currentTopics,
      isLoadingTopics: _isLoadingTopics,
      searchQuery: _controller.searchQuery,
      onSearchQueryChanged: _handleSearchQueryChanged,
      appliedCountFiltered: _controller.filteredConceptsCount,
      appliedCountTotal: _controller.totalConceptsCount,
      fetchCountPreview: _fetchLearnCountPreview,
    );
  }

  void _showDismissConfirmation() async {
    final hasProgress = _controller.exercisePerformances.isNotEmpty;
    
    if (!hasProgress) {
      // No progress to save, just dismiss
      await _controller.dismissLesson();
      return;
    }
    
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Icon(
                Icons.warning_rounded,
                color: Theme.of(context).colorScheme.error,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Leave Lesson?',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'You have completed some exercises. Do you want to save your progress?',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Discard',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              child: const Text('Save Progress'),
            ),
          ],
        );
      },
    );
    
    if (result != null) {
      if (result == true) {
        // Save progress
        await _controller.dismissLesson(saveProgress: true);
      } else {
        // Discard progress
        _controller.dismissLesson(saveProgress: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isCurrentTab && widget.singleConceptLessonRequestId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _tryHandleSingleConceptLessonRequest();
        }
      });
    }
    // Apply Leitner result that loaded in background (e.g. after login on Profile) so chart appears instantly
    if (widget.isCurrentTab && _leitnerLoadCompletedWhileUnmounted) {
      _leitnerLoadCompletedWhileUnmounted = false;
      final pending = _pendingLeitnerDistribution;
      _pendingLeitnerDistribution = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            if (pending != null) _leitnerDistribution = pending;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      });
    }
    if (widget.isCurrentTab && !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
        final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        _loadTopics(topicsProvider);
        _loadLanguages(languagesProvider);
        if (!authProvider.isInitializing) {
          _initializeController();
        }
      });
    }
    // When user opens Learn tab with no Leitner data (e.g. after login on Profile), start load so chart shows
    if (widget.isCurrentTab &&
        _controller.currentUser != null &&
        _controller.learningLanguage != null &&
        _controller.learningLanguage!.isNotEmpty &&
        _leitnerDistribution == null &&
        !_isLoadingLeitner) {
      setState(() => _isLoadingLeitner = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadLeitnerDistribution();
      });
    }
    final authProvider = Provider.of<AuthProvider>(context);
    final isLoggedOut = !authProvider.isLoggedIn;
    final isSubscriber = authProvider.currentUser?.isSubscriber ?? false;

    return Scaffold(
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final l10n = AppLocalizations.of(context)!;
          final tabIndex = _tabController.index;
          final shouldForceCardsTab =
              _controller.showReportCard || _controller.isLessonActive;

          if (shouldForceCardsTab &&
              tabIndex != 0 &&
              !_pendingForceCardsTabSwitch &&
              !widget.isCurrentTab) {
            // If Learn is not the active bottom-nav tab, ignore tab forcing to avoid fighting
            // with the outer IndexedStack.
          }

          if (shouldForceCardsTab &&
              tabIndex != 0 &&
              !_pendingForceCardsTabSwitch) {
            _pendingForceCardsTabSwitch = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (_tabController.index == 0) return;
              _tabController.animateTo(0);
            });
          }

          // =========================
          // Cards tab content
          // =========================
          Widget cardsTab;

          // When logged out, skip error state and show layout with empty data.
          // When logged in, show error state if there's an error.
          if (_controller.errorMessage != null && !isLoggedOut) {
            cardsTab = RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.7,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _controller.errorMessage!,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          } else if (_controller.showReportCard) {
            // Show report card if lesson finished.
            cardsTab = LessonReportCardWidget(
              performances: _controller.exercisePerformances,
              onDone: () async {
                await _handleReportCardDone();
              },
            );
          } else if (_controller.isLessonActive) {
            // Show exercise carousel if lesson is active.
            cardsTab = ExerciseCarouselWidget(
              exercises: _controller.exercises,
              currentIndex: _controller.currentLessonIndex,
              nativeLanguage: _controller.nativeLanguage,
              learningLanguage: _controller.learningLanguage,
              onPrevious: _controller.previousCard,
              onNext: _controller.nextCard,
              onFinish: _handleFinishLesson,
              onDismiss: _showDismissConfirmation,
              onExerciseStart: _controller.startExerciseTracking,
              onExerciseComplete: _controller.completeExerciseTracking,
            );
          } else {
            // Show start screen if lesson is not active.
            // When logged out, show dummy chart data.
            LeitnerDistribution? displayLeitnerDistribution;
            if (isLoggedOut) {
              // Dummy data: New 20, bins 1–9: 5, 4, 3, 2, 3, 3, 4, 7, 9 (bin 8=7, bin 9=9), graduated 25
              const dummyBinCounts1to9 = [5, 4, 3, 2, 3, 3, 4, 7, 9];
              final dummyBins = <LeitnerBinData>[
                for (int i = 0; i < dummyBinCounts1to9.length; i++)
                  LeitnerBinData(
                    bin: i + 1,
                    count: dummyBinCounts1to9[i],
                    countDue: 0,
                    countNotDue: dummyBinCounts1to9[i],
                  ),
                LeitnerBinData(
                  bin: 10,
                  count: 25,
                  countDue: 0,
                  countNotDue: 25,
                ), // graduated
              ];
              displayLeitnerDistribution = LeitnerDistribution(
                languageCode: '',
                distribution: dummyBins,
                newConceptsCount: 20,
              );
            } else {
              displayLeitnerDistribution = _leitnerDistribution;
            }

            cardsTab = RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LessonStartWidget(
                      showReadyToLearnHeader: false,
                      tutorialRunId: _learnTutorialRunId,
                      cardCount: _controller.concepts.length,
                      totalConceptsCount: _controller.totalConceptsCount,
                      filteredConceptsCount: _controller.filteredConceptsCount,
                      conceptsWithBothLanguagesCount: isLoggedOut
                          ? 85
                          : _controller.conceptsWithBothLanguagesCount, // dummy sum when logged out
                      conceptsWithoutCardsCount: _controller.conceptsWithoutCardsCount,
                      dueCardsCount: _controller.dueCardsCount,
                      cardsToLearn: _controller.cardsToLearn,
                      cardMode: _controller.cardMode,
                      onCardsToLearnChanged: _controller.setCardsToLearn,
                      onFilterPressed: isLoggedOut
                          ? null
                          : (isSubscriber
                              ? _showFilterSheet
                              : () => showPremiumComparisonDrawer(context)),
                      onSettingsChanged: isLoggedOut
                          ? null
                          : (cardsToLearn, cardMode) async {
                              await _controller.refresh(
                                cardsToLearn: cardsToLearn,
                                cardMode: cardMode,
                              );
                            },
                      onGenerateAndStartLesson: isLoggedOut
                          ? null
                          : (cardsToLearn, cardMode) async {
                              await _controller.generateWorkout(
                                cardsToLearn: cardsToLearn,
                                cardMode: cardMode,
                              );
                              _controller.startLesson();
                            },
                      onGetCurrentSettingsReady: (getCurrentSettings) {
                        _getCurrentWidgetSettings = getCurrentSettings;
                      },
                      leitnerDistribution: displayLeitnerDistribution,
                      languages: _languages,
                      userId: _controller.currentUser?.id,
                      onNavigateToProfile: widget.onNavigateToProfile,
                      onRefreshLeitner: isLoggedOut ? null : () => _loadLeitnerDistribution(),
                      isLoadingLeitner: isLoggedOut ? false : _isLoadingLeitner,
                      intervalStartHours:
                          _controller.currentUser?.leitnerIntervalStart ?? 23,
                      onConfigUpdated: isLoggedOut ? null : _handleConfigUpdated,
                      learningLanguageCode: _controller.learningLanguage,
                      onLearningLanguageChanged: isLoggedOut
                          ? null
                          : (String? code) async {
                              final auth = Provider.of<AuthProvider>(context, listen: false);
                              final result =
                                  await auth.updateUserLanguages(null, code);
                              if (!context.mounted) return;
                              final l10n = AppLocalizations.of(context)!;
                              if (result['success'] == true) {
                                AppSnackbar.showSuccess(
                                    context, l10n.settingsSavedSuccessfully);
                              } else {
                                AppSnackbar.showError(
                                  context,
                                  result['message'] as String? ??
                                      l10n.profileFailedToUpdateLanguages,
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            );
          }

          // =========================
          // Grammar tab content
          // =========================
          final grammarTab = GrammarCatalogTab(
            learningLanguageCode: _controller.learningLanguage,
            nativeLanguageCode: _controller.nativeLanguage,
            isCurrentTab: widget.isCurrentTab && tabIndex == 1,
            tutorialRunId: _grammarTutorialRunId,
          );

          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          final isDarkTheme = theme.brightness == Brightness.dark;
          final showTabHeaders = !_controller.isLessonActive;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScreenHeader(
                title: l10n.navLearn,
                description: l10n.learnScreenDescription,
                icon: Icons.school_rounded,
              ),
              if (showTabHeaders) ...[
                Material(
                  color: colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TabBar(
                            controller: _tabController,
                            labelColor:
                                isDarkTheme ? colorScheme.onSurface : null,
                            unselectedLabelColor: isDarkTheme
                                ? colorScheme.onSurface.withValues(alpha: 0.7)
                                : null,
                            dividerColor: Colors.transparent,
                            dividerHeight: 0,
                            tabs: [
                              Tab(text: l10n.navCards),
                              Tab(text: l10n.lemmaActionGrammarLabel),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: IconButton(
                            icon: Icon(
                              Icons.info_outline,
                              size: 20,
                              color: colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                            onPressed: _onInfoPressed,
                            style: IconButton.styleFrom(
                              padding: const EdgeInsets.all(4),
                              minimumSize: const Size(32, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            tooltip: tabIndex == 0
                                ? l10n.learnHowToUseLearn
                                : 'How grammar catalog works',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: colorScheme.outlineVariant,
                ),
              ],
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _KeepAliveTab(child: cardsTab),
                    _KeepAliveTab(child: grammarTab),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Keeps tab content state when switching away so [TabBarView] does not dispose
/// and re-run expensive initial loads.
class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.child});
  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
