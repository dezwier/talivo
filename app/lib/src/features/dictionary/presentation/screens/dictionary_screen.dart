import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_error_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/generate_lemmas_drawer.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_long_press.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/create/data/card_generation_background_service.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'helpers/dictionary_screen_data_helper.dart';
import 'helpers/dictionary_screen_export_helper.dart';
import 'helpers/dictionary_screen_generate_lemma_helper.dart';
import 'helpers/dictionary_screen_handlers_helper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'dictionary_screen_body.dart';

class DictionaryScreen extends StatefulWidget {
  final int? topicId; // Optional topic ID to filter by
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  /// Called when screen is ready so the app can open the export drawer from notifications.
  final void Function(VoidCallback openExportDrawer)? onRegisterExportDrawer;
  /// When set, login prompt (when logged out) can tap to navigate to profile tab.
  final void Function()? onNavigateToProfile;
  /// When true, omits in-body header/title row (used inside Cards hub); parent shows tabs + counters.
  final bool compactHubLayout;
  /// When set (Cards hub), updated with filtered card count for the inner tab label.
  final ValueNotifier<int?>? filteredCardCountNotifier;

  const DictionaryScreen({
    super.key,
    this.topicId,
    this.isCurrentTab = true,
    this.onRegisterExportDrawer,
    this.onNavigateToProfile,
    this.compactHubLayout = false,
    this.filteredCardCountNotifier,
  });

  @override
  State<DictionaryScreen> createState() => DictionaryScreenState();
}

class DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
  late final CardGenerationState _cardGenerationState;
  late final LanguageVisibilityManager _languageVisibilityManager;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _filterButtonKey = GlobalKey();
  final GlobalKey _tutorialFirstCardKey = GlobalKey();
  final GlobalKey _tutorialConceptInfoKey = GlobalKey();
  final GlobalKey _tutorialLemmasKey = GlobalKey();
  final GlobalKey _tutorialGenerateKey = GlobalKey();
  final GlobalKey _tutorialExportKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<VisibilityOptionsContentState> _visibilityContentKey =
      GlobalKey<VisibilityOptionsContentState>();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  Timer? _scrollDebounceTimer;
  Timer? _topicsDebounceTimer;
  Timer? _generatePreviewDebounceTimer;
  static const Duration _generatePreviewDebounceDuration = Duration(milliseconds: 400);

  // Filter state
  bool _showDescription = true;
  bool _showExtraInfo = true;
  bool _showConceptInfo = true; // Controls images, concept info, and action buttons
  List<Language> _allLanguages = [];
  List<Topic> _allTopics = [];
  bool _isLoadingTopics = false;
  bool _isLoadingConcepts = false; // Loading state for the button
  bool _isLoadingExport = false; // Loading state for export
  
  // Track previous user ID to detect login
  int? _previousUserId;
  // Track previous user languages to detect when native/learning are changed in settings
  String? _previousLangNative;
  String? _previousLangLearning;
  Set<int>? _previousTopicIds;
  
  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  /// Count of cards that are (1) owned by the logged-in user and (2) match current filters.
  /// Used to show generate FAB only when this count is > 0.
  int? _generatePreviewCardCount;
  bool _hasFetchedGeneratePreview = false;
  bool _hasPerformedInitialLoad = false;
  /// True only after the initial load started in _performInitialLoad has completed (success or error).
  /// Until then we show empty/loading so we never display items from any other load.
  bool _initialLoadCompleted = false;
  bool _isDictionaryScrolling = false;

  // Helper instances
  late final DictionaryScreenDataHelper _dataHelper;
  late final DictionaryScreenExportHelper _exportHelper;
  late final DictionaryScreenGenerateLemmaHelper _generateLemmaHelper;
  late final DictionaryScreenHandlersHelper _handlersHelper;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = DictionaryController(authProvider);
    _cardGenerationState = CardGenerationState();
    _languageVisibilityManager = LanguageVisibilityManager();
    
    // Initialize helper classes
    _dataHelper = DictionaryScreenDataHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      topicsProvider: topicsProvider,
      languagesProvider: languagesProvider,
      setAllLanguages: (languages) => setState(() => _allLanguages = languages),
      setAllTopics: (topics) => setState(() => _allTopics = topics),
      setIsLoadingTopics: (value) => setState(() => _isLoadingTopics = value),
      onControllerChanged: () => _onControllerChanged(),
      setState: () => setState(() {}),
    );
    
    _exportHelper = DictionaryScreenExportHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      getAllLanguages: () => _allLanguages,
      getIsLoadingExport: () => _isLoadingExport,
      setIsLoadingExport: (value) => setState(() => _isLoadingExport = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
      getIsSubscriber: () => authProvider.currentUser?.isSubscriber == true,
      onOpenPremiumDrawer: () {
        if (mounted) showPremiumComparisonDrawer(context);
      },
    );
    
    _generateLemmaHelper = DictionaryScreenGenerateLemmaHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      cardGenerationState: _cardGenerationState,
      getIsLoadingConcepts: () => _isLoadingConcepts,
      setIsLoadingConcepts: (value) => setState(() => _isLoadingConcepts = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
      onCardGenerationComplete: _onCardGenerationComplete,
    );
    
    // Defer so we don't call setState on parent during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onRegisterExportDrawer?.call(() => _exportHelper.showExportDrawer());
    });

    _handlersHelper = DictionaryScreenHandlersHelper(
      controller: _controller,
      getAllLanguages: () => _allLanguages,
      getAllTopics: () => _allTopics,
      getIsLoadingTopics: () => _isLoadingTopics,
      showDescription: _showDescription,
      showExtraInfo: _showExtraInfo,
      showConceptInfo: _showConceptInfo,
      setShowDescription: (value) => setState(() => _showDescription = value),
      setShowExtraInfo: (value) => setState(() => _showExtraInfo = value),
      setShowConceptInfo: (value) => setState(() => _showConceptInfo = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
    );
    
    // Initialize previous user ID and languages (for detecting login and language changes)
    _previousUserId = authProvider.currentUser?.id;
    _previousLangNative = authProvider.currentUser?.langNative;
    _previousLangLearning = authProvider.currentUser?.langLearning;

    // Refetch generate count when filters change so FAB visibility stays in sync (own cards + current filters).
    _controller.addListener(_onControllerChangedForGenerateCount);

    // Initial data load is deferred until the tab is first shown (see build() when isCurrentTab && !_hasPerformedInitialLoad).

    _scrollController.addListener(_onScroll);
    
    // Listen to provider changes
    authProvider.addListener(_onAuthChanged);
    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    
    // Listen to controller changes to update language visibility when user loads
    _controller.addListener(_onControllerChanged);
    
    // Listen to lemma generation state changes
    _cardGenerationState.addListener(() {
      if (mounted) setState(() {});
    });
    
    // Card generation task state load is done in _performInitialLoad() when tab is first shown.
  }

  /// Runs the first-time data load (dictionary, languages, topics, card generation state). Called when the tab becomes current.
  void _performInitialLoad() {
    if (!mounted) return;
    // Clear any items loaded in background (e.g. from topics-changed before tab was shown) so we never show wrong cards first.
    _controller.prepareForFirstDisplay();
    _controller.beginInitialization();
    _dataHelper.loadLanguages();
    _dataHelper.loadTopics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.topicId != null) {
          _controller.batchUpdateFilters(
            topicIds: {widget.topicId!},
            showLemmasWithoutTopic: false,
          );
        }
        _controller.initialize(onFirstLoadComplete: () {
          if (mounted) setState(() => _initialLoadCompleted = true);
        });
        _controller.endInitialization();
        if (mounted) setState(() {});
      });
    });
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id;
    _cardGenerationState.loadExistingTaskState(currentUserId).then((_) async {
      if (_cardGenerationState.isGeneratingCards) {
        final state = await CardGenerationBackgroundService.getTaskState(currentUserId);
        if (mounted && state != null) {
          final ids = state['conceptIds'] as List<dynamic>?;
          final currentIndex = state['currentIndex'] as int? ?? 0;
          final store = Provider.of<CardProcessingStore>(context, listen: false);
          if (ids != null && ids.isNotEmpty && currentIndex < ids.length) {
            store.setCurrentlyGeneratingConceptId((ids[currentIndex] as int));
          } else {
            store.setCurrentlyGeneratingConceptId(null);
          }
        }
      }
      if (mounted) {
        final store = Provider.of<CardProcessingStore>(context, listen: false);
        _cardGenerationState.startProgressPolling(
          currentUserId,
          _onCardGenerationComplete,
          onProgressUpdate: (currentConceptId, _) {
            store.setCurrentlyGeneratingConceptId(currentConceptId);
          },
        );
        if (currentUserId != null && _cardGenerationState.isGeneratingCards) {
          final token = await TokenStorage.getToken();
          CardGenerationBackgroundService.executeTask(
            userId: currentUserId,
            taskAuthToken: token,
          ).catchError((error) {
            print('Error resuming background task: $error');
            return <String, dynamic>{
              'success': false,
              'message': 'Task failed: $error',
            };
          });
        }
      }
    });
  }

  void _onControllerChanged() {
    _dataHelper.handleControllerChanged(_allLanguages, _needsResetOnLogin);
    // Clear the flag after handling
    if (_needsResetOnLogin) {
      _needsResetOnLogin = false;
    }
    _syncFilteredCardCountNotifier();
  }

  void _syncFilteredCardCountNotifier() {
    final n = widget.filteredCardCountNotifier;
    if (n == null || !mounted) return;
    final isLoggedIn = _controller.currentUser != null;
    if (!isLoggedIn || !_initialLoadCompleted) {
      if (n.value != null) n.value = null;
      return;
    }
    final count = _controller.totalItems;
    if (n.value != count) n.value = count;
  }

  /// Refetch generate count when controller state changes (e.g. filters, load completed) so FAB reflects own cards matching current filters.
  /// Debounced so many notifies in a short time result in a single API call.
  void _onControllerChangedForGenerateCount() {
    if (!_hasFetchedGeneratePreview || _controller.isLoading || !mounted) return;
    _generatePreviewDebounceTimer?.cancel();
    _generatePreviewDebounceTimer = Timer(_generatePreviewDebounceDuration, () {
      _generatePreviewDebounceTimer = null;
      if (!mounted) return;
      _refetchGeneratePreviewCount();
    });
  }

  void _onAuthChanged() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;

    // Detect login (was null, now not null)
    final wasLoggedOut = _previousUserId == null;
    final isNowLoggedIn = currentUserId != null;
    final userSwitched = _previousUserId != null && currentUserId != null && _previousUserId != currentUserId;

    if (!isNowLoggedIn) {
      // User logged out: clear generation state so next user doesn't see it
      _cardGenerationState.dismissProgress();
      Provider.of<CardProcessingStore>(context, listen: false).setCurrentlyGeneratingConceptId(null);
      _needsResetOnLogin = false;
    } else if (userSwitched) {
      // User switched: clear current display and load the new user's task if any
      _cardGenerationState.dismissProgress();
      Provider.of<CardProcessingStore>(context, listen: false).setCurrentlyGeneratingConceptId(null);
      _attachGenerationStateAndResumeIfNeeded(currentUserId);
    }

    // If user just logged in (including same user after logout), load their generation state so progress shows in drawer
    if (wasLoggedOut && isNowLoggedIn) {
      _attachGenerationStateAndResumeIfNeeded(currentUserId);
    }

    // If user just logged in, reset language visibility settings
    if (wasLoggedOut && isNowLoggedIn) {
      if (_allLanguages.isNotEmpty) {
        final sourceCode = currentUser?.langNative;
        final targetCode = currentUser?.langLearning;
        _languageVisibilityManager.initializeForLoggedInUser(
          _allLanguages,
          sourceCode,
          targetCode,
          forceReset: true,
        );
        final visibleCodes = _languageVisibilityManager.getVisibleLanguageCodes();
        _controller.setVisibleLanguageCodes(visibleCodes);
        _controller.setLanguageCodes(visibleCodes);
        _needsResetOnLogin = false;
      } else {
        _needsResetOnLogin = true;
      }
    }

    // If same user changed native/learning language in settings, update dictionary visibility and refresh
    final sameUser = currentUserId != null && currentUserId == _previousUserId;
    final languagesChanged = sameUser &&
        (currentUser?.langNative != _previousLangNative ||
            currentUser?.langLearning != _previousLangLearning);
    if (isNowLoggedIn && languagesChanged && _allLanguages.isNotEmpty) {
      final sourceCode = currentUser?.langNative;
      final targetCode = currentUser?.langLearning;
      _languageVisibilityManager.initializeForLoggedInUser(
        _allLanguages,
        sourceCode,
        targetCode,
        forceReset: true,
      );
      final visibleCodes = _languageVisibilityManager.getVisibleLanguageCodes();
      _controller.setVisibleLanguageCodes(visibleCodes);
      _controller.setLanguageCodes(visibleCodes);
    }

    _previousUserId = currentUserId;
    _previousLangNative = currentUser?.langNative;
    _previousLangLearning = currentUser?.langLearning;
    _dataHelper.loadTopics();
    _controller.refresh();
    if (mounted) {
      setState(() {});
    }
  }
  
  void _onTopicsChanged() {
    // Sync topic filter from provider only; do not full-refresh dictionary (reduces API storm on app start).
    // User can pull-to-refresh to refetch dictionary when needed.
    _topicsDebounceTimer?.cancel();
    _topicsDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      _topicsDebounceTimer = null;
      if (!mounted) return;
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      final currentTopicIds = topicsProvider.topics.map((t) => t.id).toSet();
      final topicsChanged = _previousTopicIds != null && _previousTopicIds != currentTopicIds;
      _previousTopicIds = currentTopicIds;
      _dataHelper.loadTopics();
      if (topicsChanged &&
          widget.isCurrentTab &&
          _controller.currentUser != null &&
          !_controller.isLoading) {
        _controller.refresh();
      }
      if (mounted) setState(() {});
    });
  }
  
  void _onLanguagesChanged() {
    // Update languages when provider changes
    _dataHelper.loadLanguages();
  }
  

  @override
  void dispose() {
    _removeTutorialOverlay();
    _scrollDebounceTimer?.cancel();
    _topicsDebounceTimer?.cancel();
    _generatePreviewDebounceTimer?.cancel();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _controller.removeListener(_onControllerChangedForGenerateCount);
    _cardGenerationState.dispose();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }
  
  /// Loads existing generation state for [currentUserId], reattaches polling, and resumes executeTask if a run is in progress.
  void _attachGenerationStateAndResumeIfNeeded(int? currentUserId) {
    if (currentUserId == null) return;
    _cardGenerationState.loadExistingTaskState(currentUserId).then((_) async {
      if (!mounted) return;
      if (_cardGenerationState.isGeneratingCards) {
        final state = await CardGenerationBackgroundService.getTaskState(currentUserId);
        if (mounted && state != null) {
          final ids = state['conceptIds'] as List<dynamic>?;
          final currentIndex = state['currentIndex'] as int? ?? 0;
          final store = Provider.of<CardProcessingStore>(context, listen: false);
          if (ids != null && ids.isNotEmpty && currentIndex < ids.length) {
            store.setCurrentlyGeneratingConceptId((ids[currentIndex] as int));
          } else {
            store.setCurrentlyGeneratingConceptId(null);
          }
        }
      }
      if (mounted) {
        final store = Provider.of<CardProcessingStore>(context, listen: false);
        _cardGenerationState.startProgressPolling(
          currentUserId,
          _onCardGenerationComplete,
          onProgressUpdate: (currentConceptId, _) {
            store.setCurrentlyGeneratingConceptId(currentConceptId);
          },
        );
        if (_cardGenerationState.isGeneratingCards) {
          final token = await TokenStorage.getToken();
          CardGenerationBackgroundService.executeTask(
            userId: currentUserId,
            taskAuthToken: token,
          ).catchError((error) {
            print('Error resuming background task: $error');
            return <String, dynamic>{'success': false, 'message': 'Task failed: $error'};
          });
        }
        setState(() {});
      }
    });
  }

  void _onCardGenerationComplete() {
    Provider.of<CardProcessingStore>(context, listen: false).setCurrentlyGeneratingConceptId(null);
    if (!_cardGenerationState.isCancelled) {
      final cardsProcessed = _cardGenerationState.conceptsProcessed;
      _addBatchCompleteNotification(cardsProcessed);
      // Create dedicated batch_ready record in user_notification when the whole batch is done
      if (cardsProcessed > 0) {
        NotificationsService.ensureBatchReady(cardsProcessed).then((_) {
          if (mounted) {
            Provider.of<UserNotificationStore>(context, listen: false).refresh();
          }
        });
      } else {
        Provider.of<UserNotificationStore>(context, listen: false).refresh();
      }
    }
    // Refresh dictionary to show new cards
    _controller.refresh();
    _cardGenerationState.clearCurrentConcept();
  }

  void _addBatchCompleteNotification(int cardsProcessed) {
    // Server creates batch_ready notification; refresh so bell shows it.
    Provider.of<UserNotificationStore>(context, listen: false).refresh();
  }
  
  // Open generate lemmas drawer
  void openGenerateLemmasDrawer(BuildContext context) {
    final visibleLanguages = _languageVisibilityManager.getVisibleLanguageCodes();
    
    if (visibleLanguages.isEmpty) {
      AppSnackbar.showError(context, 'Please select at least one visible language');
      return;
    }
    
    showGenerateLemmasDrawer(
      context: context,
      cardGenerationState: _cardGenerationState,
      onConfirmGenerate: () => _generateLemmaHelper.handleGenerateLemmas(),
      visibleLanguageCodes: visibleLanguages,
      getRemainingToday: () async {
        final quota = await ConceptService.getDailyQuota();
        final data = quota['data'] as Map<String, dynamic>?;
        return data?['remaining_today'] as int?;
      },
      getConceptsToGeneratePreview: () => _generateLemmaHelper.getConceptsToGeneratePreview(),
      onCancel: () => _cardGenerationState.handleCancel(Provider.of<AuthProvider>(context, listen: false).currentUser?.id),
    );
  }
  
  void showFilteringMenu(BuildContext context) {
    final firstVisibleLanguage = _languageVisibilityManager.languagesToShow.isNotEmpty
        ? _languageVisibilityManager.languagesToShow.first
        : null;
    final trailingContent = VisibilityOptionsContent(
      key: _visibilityContentKey,
      allLanguages: _allLanguages,
      languageVisibility: _languageVisibilityManager.languageVisibility,
      showDescription: _showDescription,
      showExtraInfo: _showExtraInfo,
      showConceptInfo: _showConceptInfo,
      controller: _controller,
      firstVisibleLanguage: firstVisibleLanguage,
      onLanguageVisibilityToggled: (languageCode) {
        setState(() {});
        _languageVisibilityManager.toggleLanguageVisibility(languageCode);
        _controller.setLanguageCodes(_languageVisibilityManager.getVisibleLanguageCodes());
        _controller.setVisibleLanguageCodes(_languageVisibilityManager.getVisibleLanguageCodes());
        _refetchGeneratePreviewCount();
      },
      onShowDescriptionChanged: (value) {
        setState(() => _showDescription = value);
      },
      onShowExtraInfoChanged: (value) {
        setState(() => _showExtraInfo = value);
      },
      onShowConceptInfoChanged: (value) {
        setState(() => _showConceptInfo = value);
      },
      showAdvancedHeader: false,
    );
    _handlersHelper.showFilteringMenu(
      trailingContent: trailingContent,
      onTrailingApplyPending: () => _visibilityContentKey.currentState?.applyPendingChanges(),
    );
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary list to get updated item
    await _controller.refresh();
  }
  
  void showExportDrawer(BuildContext context) {
    _exportHelper.showExportDrawer();
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startDictionaryTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  /// Starts the dictionary cards / FAB tutorial (used by Cards hub info button).
  void startDictionaryTutorial() => _startDictionaryTutorial();

  TutorialStepConfig _buildTutorialSteps() {
    // Built fresh each time so we reflect current state (e.g. FABs visible).
    // Inflate amounts: smaller for FABs (0) so highlight is tight; 8 for card areas.
    final l10n = AppLocalizations.of(context)!;
    final hasCards = _controller.filteredItems.isNotEmpty;
    final showGenerate = _generatePreviewCardCount != null && _generatePreviewCardCount! > 0;
    final showExport = context.read<AuthProvider>().currentUser?.isSubscriber == true;
    final keys = <GlobalKey>[];
    final messages = <String>[
      l10n.dictionaryTutorialIntro,
    ];
    final inflates = <double>[];
    if (hasCards) {
      keys.addAll([_tutorialConceptInfoKey, _tutorialLemmasKey]);
      messages.addAll([
        l10n.dictionaryTutorialImageCaption,
        l10n.dictionaryTutorialGenerated,
      ]);
      inflates.addAll([8.0, 8.0]);
    }
    if (showGenerate) {
      keys.add(_tutorialGenerateKey);
      messages.add(l10n.dictionaryTutorialGenerate);
      inflates.add(0.0);
    }
    if (showExport) {
      keys.add(_tutorialExportKey);
      messages.add(l10n.dictionaryTutorialExport);
      inflates.add(0.0);
    }
    keys.add(_filterButtonKey);
    messages.add(l10n.dictionaryTutorialFilter);
    inflates.add(0.0);
    return TutorialStepConfig(messages: messages, keys: keys, inflates: inflates);
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final config = _buildTutorialSteps();
    if (config.messages.isEmpty) return;
    final step = _tutorialStep.clamp(0, config.stepCount - 1);
    _tutorialStep = step;
    if (step >= config.stepCount) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: step,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        setState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  void _onScroll() {
    // Cancel previous timer
    _scrollDebounceTimer?.cancel();
    
    // Debounce scroll events to reduce CPU usage
    _scrollDebounceTimer = Timer(const Duration(milliseconds: 200), () {
      if (_scrollController.position.pixels >= 
          _scrollController.position.maxScrollExtent * 0.8) {
        // Load more when 80% scrolled
        _controller.loadMoreDictionary();
      }
    });
  }

  /// Scrolls the dictionary list back to the start.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  /// Refetches generate preview count (e.g. after language visibility changes) so FAB visibility updates.
  Future<void> _refetchGeneratePreviewCount() async {
    final visibleLanguages = _languageVisibilityManager.getVisibleLanguageCodes();
    if (!mounted) return;
    if (visibleLanguages.isEmpty) {
      setState(() => _generatePreviewCardCount = 0);
      return;
    }
    final preview = await _generateLemmaHelper.getConceptsToGeneratePreview();
    if (!mounted) return;
    final v = preview?['cardCount'];
    final count = v is int ? v : (v is num ? v.toInt() : 0);
    setState(() => _generatePreviewCardCount = count);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isCurrentTab && !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _performInitialLoad();
      });
      // First time showing tab: show loading immediately so we never paint stale items from background loads.
      if (_controller.currentUser != null) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
    }
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final isLoggedIn = _controller.currentUser != null;
        // When logged out, show body immediately with dummy card (no loading).
        // When logged in, show empty/loading until OUR initial load has completed; never show items from any other load.
        if (isLoggedIn && !_initialLoadCompleted) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
        // One-time fetch of generate preview count for FAB visibility
        if (!_hasFetchedGeneratePreview) {
          _hasFetchedGeneratePreview = true;
          final visibleLanguages = _languageVisibilityManager.getVisibleLanguageCodes();
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            if (visibleLanguages.isEmpty) {
              setState(() => _generatePreviewCardCount = 0);
              return;
            }
            final preview = await _generateLemmaHelper.getConceptsToGeneratePreview();
            if (!mounted) return;
            final v = preview?['cardCount'];
            final count = v is int ? v : (v is num ? v.toInt() : 0);
            setState(() => _generatePreviewCardCount = count);
          });
        }

        if (_controller.errorMessage != null) {
          return Scaffold(
            body: DictionaryErrorState(
              errorMessage: _controller.errorMessage!,
              onRetry: _controller.refresh,
            ),
          );
        }

        final compact = widget.compactHubLayout;
        if (compact) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncFilteredCardCountNotifier();
          });
        }
        return DictionaryScreenBody(
          scrollController: _scrollController,
          scaffoldKey: _scaffoldKey,
          controller: _controller,
          languageVisibilityManager: _languageVisibilityManager,
          showDescription: _showDescription,
          showExtraInfo: _showExtraInfo,
          showConceptInfo: _showConceptInfo,
          generatePreviewCardCount: _generatePreviewCardCount,
          isLoadingConcepts: _isLoadingConcepts,
          isLoadingExport: _isLoadingExport,
          filterButtonKey: _filterButtonKey,
          tutorialFirstCardKey: _tutorialFirstCardKey,
          tutorialConceptInfoKey: _tutorialConceptInfoKey,
          tutorialLemmasKey: _tutorialLemmasKey,
          tutorialGenerateKey: _tutorialGenerateKey,
          tutorialExportKey: _tutorialExportKey,
          phraseCountText: isLoggedIn ? _buildPhraseCountText() : '',
          isLoggedIn: isLoggedIn,
          onRefresh: _controller.refresh,
          onFilterPressed: () => showFilteringMenu(context),
          onGeneratePressed: () => openGenerateLemmasDrawer(context),
          onExportPressed: () => showExportDrawer(context),
          onStartTutorial: compact ? () {} : _startDictionaryTutorial,
          onNavigateToProfile: widget.onNavigateToProfile,
          compactHubLayout: compact,
          fabOpacity: _isDictionaryScrolling ? 0.5 : 1.0,
          onScrollActivityChanged: (isScrolling) {
            if (!mounted || _isDictionaryScrolling == isScrolling) return;
            setState(() => _isDictionaryScrolling = isScrolling);
          },
          itemBuilder: (item, isFirstCard) =>
              _buildDictionaryItem(item, isFirstCard: isFirstCard),
        );
      },
    );
  }

  Widget _buildDictionaryItem(PairedDictionaryItem item, {bool isFirstCard = false}) {
    final isDummyItem = item.conceptId == 0;
    final uid = _controller.currentUser?.id;
    final l10n = AppLocalizations.of(context)!;
    final showLongPress = !isDummyItem && uid != null;
    final editEnabled =
        showLongPress && userCanEditConcept(item, uid, _allTopics);
    final learnAvail = learnCardAvailability(
      item: item,
      currentUserId: uid,
      learningLanguageCode: _controller.targetLanguageCode,
    );
    final learnEnabled = learnAvail == LearnCardAvailability.available;
    return DictionaryItemWidget(
      item: item,
      sourceLanguageCode: _controller.sourceLanguageCode,
      targetLanguageCode: _controller.targetLanguageCode,
      languageVisibility: isDummyItem
          ? <String, bool>{} // Dummy: show both EN and IT, no visibility filter
          : _languageVisibilityManager.languageVisibility,
      languagesToShow: isDummyItem
          ? ['en', 'it'] // Dummy: hardcoded English and Italian lemmas
          : (_languageVisibilityManager.languagesToShow.isNotEmpty
              ? _languageVisibilityManager.languagesToShow
              : item.cards.map((c) => c.languageCode).toList()),
      showDescription: _showDescription,
      showExtraInfo: _showExtraInfo,
      showImage: _showConceptInfo,
      showConceptInfo: _showConceptInfo,
      showActionButtons: _showConceptInfo && !isDummyItem,
      allItems: _controller.filteredItems,
      onTap: null,
      showLongPressActions: showLongPress,
      editEnabled: editEnabled,
      editDisabledMessage:
          editEnabled ? '' : l10n.dictionaryLongPressEditDisabled,
      onEditPressed: () => _handlersHelper.handleEdit(item, null),
      learnEnabled: learnEnabled,
      learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
      onLearnPressed: () =>
          SingleConceptLessonNotifier().request(item.conceptId),
      onDelete: isDummyItem ? null : () => _handlersHelper.handleDelete(item),
      onItemUpdated: isDummyItem ? null : (updatedItem) => _handleItemUpdated(updatedItem),
      currentUserId: _controller.currentUser?.id,
      tutorialCardKey: isFirstCard ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey: isFirstCard ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isFirstCard ? _tutorialLemmasKey : null,
    );
  }

  String _buildPhraseCountText() {
    final l10n = AppLocalizations.of(context)!;
    final totalConcepts = _controller.totalConceptCount ?? 0;
    final filteredLemmas = _controller.totalItems;
    final conceptLabel = totalConcepts == 1 ? l10n.dictionaryConceptSingular : l10n.dictionaryConceptPlural;
    return '$totalConcepts $conceptLabel • $filteredLemmas ${l10n.dictionaryFilteredLabel}';
  }

}


