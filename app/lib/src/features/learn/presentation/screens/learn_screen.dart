import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/common_widgets/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  late final LearnController _controller;
  List<Topic> _topics = [];
  bool _isLoadingTopics = false;
  Map<String, dynamic> Function()? _getCurrentWidgetSettings;
  
  // Leitner distribution state
  LeitnerDistribution? _leitnerDistribution;
  bool _isLoadingLeitner = false;
  List<Language> _languages = [];

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = LearnController(authProvider);
    _controller.addListener(_onControllerChanged);
    
    // Load topics and languages from providers
    _loadTopics(topicsProvider);
    _loadLanguages(languagesProvider);
    
    // Listen to provider changes
    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    
    // Listen to auth provider changes (for login/logout)
    authProvider.addListener(_onAuthChanged);
    
    // Wait for auth provider to finish initializing, then initialize controller
    if (authProvider.isInitializing) {
      // Wait for initialization to complete
      authProvider.addListener(_onAuthInitialized);
    } else {
      _initializeController();
    }
  }

  @override
  void dispose() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthInitialized);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onAuthInitialized() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isInitializing) {
      authProvider.removeListener(_onAuthInitialized);
      _initializeController();
    }
  }

  void _onAuthChanged() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.isLoggedIn) {
      // User logged in - refresh controller's user state and re-initialize
      await _controller.refreshUser();
      // Do NOT call _loadTopics here: TopicsProvider reloads asynchronously on login,
      // so it may still have public-only topics. Let _onTopicsChanged run when the
      // provider finishes loading (with all topics); then we set all topic IDs.
      _initializeController();
    } else {
      // User logged out - clear Leitner distribution and update UI
      if (mounted) {
        setState(() {
          _leitnerDistribution = null;
          _isLoadingLeitner = false;
        });
      }
    }
  }

  void _initializeController() {
    _controller.initialize().then((_) {
      _loadLeitnerDistribution();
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
    // Wait for DB update to complete if it's still in progress
    await _controller.waitForDbUpdate();
    
    // Dismiss the report card first so old content is visible while refreshing
    _controller.dismissReportCard();
    if (mounted) {
      setState(() {});
    }
    
    // Do not call authProvider.refreshUser() here: it would notify and trigger
    // _onAuthChanged -> _initializeController(), starting a second loadNewCards()
    // that races with the single refresh() below (causing the lesson to interrupt/reload).
    // Lesson completion does not change the User profile.
    await _controller.refreshUser();
    
    // Refresh Leitner distribution after lesson completion to show updated bin counts
    await _loadLeitnerDistribution();
    
    // Generate a new lesson with the same settings (single load, no duplicate)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    
    if (mounted) {
      setState(() {});
    }
  }

  void _loadTopics(TopicsProvider topicsProvider) {
    setState(() {
      _isLoadingTopics = topicsProvider.isLoading;
      _topics = topicsProvider.topics;
    });
    
    // Initialize all topics as selected by default if no topics are currently selected
    // This ensures all topics are ON by default
    // Check after setState to ensure we have the latest topics
    // Note: Empty set means "all topics" in the controller, but we want to explicitly
    // set all topic IDs so the filter sheet shows them as selected
    if (_topics.isNotEmpty) {
      final allTopicIds = _topics.map((t) => t.id).toSet();
      // If no topics are selected (empty set means all), set all topic IDs explicitly
      // This ensures the filter sheet shows all topics as selected
      if (_controller.selectedTopicIds.isEmpty) {
        _controller.batchUpdateFilters(topicIds: allTopicIds);
      } else {
        // Only add new topics if ALL currently available topics are selected
        // This means user wants everything, so new topics should be auto-enabled
        // If user has disabled some topics, preserve exact selection
        final currentSelected = _controller.selectedTopicIds;
        final allCurrentlySelected = allTopicIds.isNotEmpty && 
                                     currentSelected.length >= allTopicIds.length &&
                                     allTopicIds.every((id) => currentSelected.contains(id));
        
        if (allCurrentlySelected) {
          // All available topics are selected, so add any new ones that appeared
          final newTopics = allTopicIds.difference(currentSelected);
          if (newTopics.isNotEmpty) {
            final updatedSelection = currentSelected.union(newTopics);
            _controller.batchUpdateFilters(topicIds: updatedSelection);
          }
        }
        // If user has disabled topics, preserve exact selection (don't add new ones)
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
    // Refresh cards when topics change (e.g., after following/unfollowing a topic)
    // This ensures the filter sheet and card counts reflect the updated topic list
    if (_controller.currentUser != null && !_controller.isLoading) {
      // Only refresh if we have cards loaded (not on initial load)
      if (_controller.concepts.isNotEmpty || _controller.totalConceptsCount > 0) {
        _controller.refresh();
      }
    }
  }
  
  void _onLanguagesChanged() {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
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
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: _controller.getEffectiveLearningStatus(),
      );

      if (mounted) {
        // Verify user is still logged in and is the same user before setting distribution
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          // User logged out or changed during async call - don't set distribution
          setState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          return;
        }

        if (result['success'] == true) {
          final distribution = result['data'] as LeitnerDistribution;
          
          // Derive max bin from data (minimum 10 for empty state)
          final maxBinFromData = distribution.distribution.isEmpty
              ? 10
              : distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
          final maxBin = maxBinFromData < 10 ? 10 : maxBinFromData;
          
          final binDataMap = <int, LeitnerBinData>{};
          for (final binData in distribution.distribution) {
            binDataMap[binData.bin] = binData;
          }
          
          // Include bin 0 (new cards not yet in any bin) so lesson counts can show "New" correctly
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
          );
          
          // Extract available bins and set them in controller
          final availableBins = completeDistribution
              .where((binData) => binData.count > 0)
              .map((binData) => binData.bin)
              .toList()
            ..sort();
          _controller.setAvailableBins(availableBins);
          
          // If selected bins is empty, initialize with all available bins
          if (_controller.selectedLeitnerBins.isEmpty && availableBins.isNotEmpty) {
            _controller.batchUpdateFilters(leitnerBins: availableBins.toSet());
          }
          
          setState(() {
            _leitnerDistribution = completeLeitnerDistribution;
            _isLoadingLeitner = false;
          });
        } else {
          // On error, keep old distribution if we had one, otherwise clear it
          setState(() {
            if (oldDistribution == null) {
              _leitnerDistribution = null;
            }
            _isLoadingLeitner = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        // Verify user is still logged in before clearing state
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          // User logged out or changed - clear distribution
          setState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
        } else {
          // On error, keep old distribution if we had one, otherwise clear it
          setState(() {
            if (oldDistribution == null) {
              _leitnerDistribution = null;
            }
            _isLoadingLeitner = false;
          });
        }
      }
    }
  }

  /// Extract available bins from Leitner distribution
  List<int> _getAvailableBins() {
    if (_leitnerDistribution == null) return [];
    return _leitnerDistribution!.distribution
        .where((binData) => binData.count > 0)
        .map((binData) => binData.bin)
        .toList()
      ..sort();
  }

  /// Effective max bins for filter UI (from distribution or default 20).
  /// Uses at least defaultMaxBinsForFilter so the filter always shows the full bin range
  /// even when the distribution is filtered by bins/status.
  int _getEffectiveMaxBinsForFilter() {
    const defaultMax = 20; // Keep in sync with LearnFilterController.defaultMaxBinsForFilter
    if (_leitnerDistribution == null || _leitnerDistribution!.distribution.isEmpty) {
      return defaultMax;
    }
    final maxFromData = _leitnerDistribution!.distribution
        .map((d) => d.bin)
        .reduce((a, b) => a > b ? a : b);
    final fromData = maxFromData < 10 ? 10 : (maxFromData > 50 ? 50 : maxFromData);
    return fromData > defaultMax ? fromData : defaultMax;
  }

  void _showFilterSheet() {
    // Reload topics if they're empty (in case they weren't loaded yet)
    if (_topics.isEmpty && !_isLoadingTopics) {
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      _loadTopics(topicsProvider);
    }
    
    // Ensure all topics are selected by default if none are currently selected
    // This ensures the filter sheet shows all topics as selected
    if (_topics.isNotEmpty && _controller.selectedTopicIds.isEmpty) {
      final allTopicIds = _topics.map((t) => t.id).toSet();
      _controller.batchUpdateFilters(topicIds: allTopicIds);
    }
    
    showFilterSheet(
      context: context,
      filterState: _controller,
      availableBins: _getAvailableBins(),
      userId: _controller.currentUser?.id,
      maxBins: _getEffectiveMaxBinsForFilter(),
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        bool? hasImages,
        bool? hasNoImages,
        bool? hasAudio,
        bool? hasNoAudio,
        bool? isComplete,
        bool? isIncomplete,
        Set<int>? leitnerBins,
        Set<String>? learningStatus,
      }) async {
        _controller.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          hasImages: hasImages,
          hasNoImages: hasNoImages,
          hasAudio: hasAudio,
          hasNoAudio: hasNoAudio,
          isComplete: isComplete,
          isIncomplete: isIncomplete,
          leitnerBins: leitnerBins,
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
      topics: _topics,
      isLoadingTopics: _isLoadingTopics,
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
    final authProvider = Provider.of<AuthProvider>(context);
    final isLoggedOut = !authProvider.isLoggedIn;
    
    return Scaffold(
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          // Show loading state only on initial load (not when refreshing)
          // Skip loading state when logged out - show layout immediately
          if (_controller.isLoading && !_controller.isRefreshing && !isLoggedOut) {
            return RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.7,
                  child: const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ),
              ),
            );
          }

          // When logged out, skip error state and show layout with empty data
          // When logged in, show error state if there's an error
          if (_controller.errorMessage != null && !isLoggedOut) {
            return RefreshIndicator(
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
          }

          // Show report card if lesson finished
          if (_controller.showReportCard) {
            return LessonReportCardWidget(
              performances: _controller.exercisePerformances,
              onDone: () async {
                await _handleReportCardDone();
              },
            );
          }

          // Show exercise carousel if lesson is active
          if (_controller.isLessonActive) {
            return ExerciseCarouselWidget(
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
          }

          // Show start screen if lesson is not active
          // When logged out, always create empty leitner distribution (ignore any old data)
          LeitnerDistribution? displayLeitnerDistribution;
          if (isLoggedOut) {
            final maxBins = 10;
            final emptyBins = List.generate(
              maxBins,
              (index) => LeitnerBinData(
                bin: index + 1,
                count: 0,
                countDue: 0,
                countNotDue: 0,
              ),
            );
            displayLeitnerDistribution = LeitnerDistribution(
              languageCode: '', // Empty language code when logged out
              distribution: emptyBins,
            );
          } else {
            // When logged in, use the actual distribution
            displayLeitnerDistribution = _leitnerDistribution;
          }
          
          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ScreenHeader(
                    title: 'Learn',
                    description: 'Practice your flashcards using spaced repetition. Start a lesson to review new cards or reinforce what you\'ve already learned.',
                    icon: Icons.school_rounded,
                  ),
                  LessonStartWidget(
                    cardCount: _controller.concepts.length,
                    totalConceptsCount: _controller.totalConceptsCount,
                    filteredConceptsCount: _controller.filteredConceptsCount,
                    conceptsWithBothLanguagesCount: _controller.conceptsWithBothLanguagesCount,
                    conceptsWithoutCardsCount: _controller.conceptsWithoutCardsCount,
                    dueCardsCount: _controller.dueCardsCount,
                    cardsToLearn: _controller.cardsToLearn,
                    cardMode: _controller.cardMode,
                    onCardsToLearnChanged: _controller.setCardsToLearn,
                    onFilterPressed: isLoggedOut ? null : _showFilterSheet,
                    onSettingsChanged: isLoggedOut ? null : (cardsToLearn, cardMode) async {
                      await _controller.refresh(
                        cardsToLearn: cardsToLearn,
                        cardMode: cardMode,
                      );
                    },
                    onGenerateAndStartLesson: isLoggedOut ? null : (cardsToLearn, cardMode) async {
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
                    onRefreshLeitner: isLoggedOut ? null : () => _loadLeitnerDistribution(),
                    isLoadingLeitner: isLoggedOut ? false : _isLoadingLeitner,
                    intervalStartHours: _controller.currentUser?.leitnerIntervalStart ?? 23,
                    onConfigUpdated: isLoggedOut ? null : _handleConfigUpdated,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
