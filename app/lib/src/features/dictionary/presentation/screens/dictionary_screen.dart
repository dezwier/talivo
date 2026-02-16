import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_empty_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_error_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_empty_search_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/generate_lemmas_drawer.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/create/data/card_generation_background_service.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'helpers/dictionary_screen_data_helper.dart';
import 'helpers/dictionary_screen_export_helper.dart';
import 'helpers/dictionary_screen_generate_lemma_helper.dart';
import 'helpers/dictionary_screen_handlers_helper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

class DictionaryScreen extends StatefulWidget {
  final int? topicId; // Optional topic ID to filter by
  /// Called when screen is ready so the app can open the export drawer from notifications.
  final void Function(VoidCallback openExportDrawer)? onRegisterExportDrawer;

  const DictionaryScreen({
    super.key,
    this.topicId,
    this.onRegisterExportDrawer,
  });

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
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
  
  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  /// Count of cards that are (1) owned by the logged-in user and (2) match current filters.
  /// Used to show generate FAB only when this count is > 0.
  int? _generatePreviewCardCount;
  bool _hasFetchedGeneratePreview = false;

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
      languageVisibilityManager: _languageVisibilityManager,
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
    
    // Initialize previous user ID
    _previousUserId = authProvider.currentUser?.id;

    // Refetch generate count when filters change so FAB visibility stays in sync (own cards + current filters).
    _controller.addListener(_onControllerChangedForGenerateCount);

    // Defer first load so language/topic filters are applied first (single initial load).
    _controller.beginInitialization();
    _dataHelper.loadLanguages();
    _dataHelper.loadTopics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.topicId != null) {
          _controller.batchUpdateFilters(
            topicIds: {widget.topicId!},
            showLemmasWithoutTopic: false,
          );
        }
        _controller.initialize();
        _controller.endInitialization();
        if (mounted) setState(() {});
      });
    });
    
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
    
    // Load existing task state for current user and start polling; resume task if app was closed mid-run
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
        // Resume the background loop if we restored a running task (e.g. after app was killed)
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
  }

  /// Refetch generate count when controller state changes (e.g. filters, load completed) so FAB reflects own cards matching current filters.
  void _onControllerChangedForGenerateCount() {
    if (!_hasFetchedGeneratePreview || _controller.isLoading || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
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

    _previousUserId = currentUserId;
    _dataHelper.loadTopics();
    _controller.refresh();
    if (mounted) {
      setState(() {});
    }
  }
  
  void _onTopicsChanged() {
    // Debounce: avoid duplicate refresh when TopicsProvider notifies multiple times (e.g. on app start)
    _topicsDebounceTimer?.cancel();
    _topicsDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      _topicsDebounceTimer = null;
      if (!mounted) return;
      _dataHelper.loadTopics();
      _controller.refresh();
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
    }
    // Refresh dictionary to show new cards
    _controller.refresh();
    _cardGenerationState.clearCurrentConcept();
  }

  void _addBatchCompleteNotification(int cardsProcessed) {
    final store = Provider.of<TaskNotificationStore>(context, listen: false);
    ConceptService.getDailyQuota().then((quota) {
      if (!mounted) return;
      final data = quota['data'] as Map<String, dynamic>?;
      final remaining = data?['remaining_today'] as int?;
      final title = remaining != null
          ? 'Generated lemmas for $cardsProcessed card${cardsProcessed == 1 ? '' : 's'}. $remaining cards left today.'
          : 'Lemma generation done';
      store.addCompleted(HeavyTaskType.generateLemmas, title: title);
    }).catchError((_) {
      if (mounted) store.addCompleted(HeavyTaskType.generateLemmas);
    });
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

  (List<GlobalKey>, List<String>, List<double>) _buildTutorialSteps() {
    // Built fresh each time so we reflect current state (e.g. FABs visible).
    // Inflate amounts: smaller for FABs (0) so highlight is tight; 8 for card areas.
    final hasCards = _controller.filteredItems.isNotEmpty;
    final showGenerate = _generatePreviewCardCount != null && _generatePreviewCardCount! > 0;
    final showExport = context.read<AuthProvider>().currentUser?.isSubscriber == true;
    final keys = <GlobalKey>[];
    final messages = <String>[
      'Dictionary\n\nThis is your Dictionary—all the cards you\'re learning in one place.\n\nBrowse and search your cards, filter by topic or status, and generate or export content.\n\nTap anywhere to continue.',
    ];
    final inflates = <double>[];
    if (hasCards) {
      keys.addAll([_tutorialConceptInfoKey, _tutorialLemmasKey]);
      messages.addAll([
        'This is the image and caption you (or somebody else) provided.',
        'This is the generated part: the translation, IPA pronunciation symbols, and a description, by default in both your native and learning language.',
      ]);
      inflates.addAll([8.0, 8.0]);
    }
    if (showGenerate) {
      keys.add(_tutorialGenerateKey);
      messages.add('Generate lemmas for new languages here!');
      inflates.add(0.0);
    }
    if (showExport) {
      keys.add(_tutorialExportKey);
      messages.add('Export the visible cards to a nice PDF format for printing!');
      inflates.add(0.0);
    }
    keys.add(_filterButtonKey);
    messages.add('Filter which cards are shown as well as what information is being displayed.');
    inflates.add(0.0);
    return (keys, messages, inflates);
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final overlay = Overlay.of(context);
    final (keys, messages, inflates) = _buildTutorialSteps();
    if (messages.isEmpty) return;
    final step = _tutorialStep.clamp(0, messages.length - 1);
    _tutorialStep = step;
    if (step >= messages.length) return;
    final isIntroStep = step == 0;
    final key = isIntroStep ? null : keys[step - 1];
    final message = messages[step];
    final inflateAmount = isIntroStep ? 8.0 : (step - 1 < inflates.length ? inflates[step - 1] : 8.0);
    final isLast = step == messages.length - 1;

    _tutorialOverlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final size = MediaQuery.sizeOf(overlayContext);
        Rect? highlightRect;
        double? tooltipTop;
        double? tooltipBottom;
        double? tooltipLeft;
        double? tooltipRight;
        if (isIntroStep) {
          tooltipTop = 48.0;
          tooltipLeft = 24.0;
          tooltipRight = 24.0;
        } else {
          final box = key!.currentContext?.findRenderObject() as RenderBox?;
          Rect? targetRect;
          if (box != null && box.hasSize) {
            targetRect = box.localToGlobal(Offset.zero) & box.size;
          }
          highlightRect = targetRect != null
              ? (inflateAmount > 0 ? targetRect.inflate(inflateAmount) : targetRect)
              : null;
          final effectiveHighlightRect = highlightRect ?? Rect.fromLTWH(24, 100, size.width - 48, 120);
          if (highlightRect != null) {
            const topMargin = 16.0;
            const bottomMargin = 24.0;
            const maxTooltipHeight = 320.0;
            final rect = effectiveHighlightRect;
            final bottomLimit = size.height - bottomMargin;
            final preferredBelow = rect.bottom + 12;
            if (preferredBelow + maxTooltipHeight <= bottomLimit) {
              tooltipTop = preferredBelow.clamp(topMargin, bottomLimit - maxTooltipHeight);
            } else if (rect.top - 12 - maxTooltipHeight >= topMargin) {
              tooltipBottom = size.height - (rect.top - 12);
            } else {
              tooltipTop = (rect.bottom - maxTooltipHeight).clamp(topMargin, bottomLimit - maxTooltipHeight);
            }
            tooltipLeft = effectiveHighlightRect.left.clamp(16.0, size.width - 280);
          }
        }
        final introParts = isIntroStep && message.contains('\n\n')
            ? message.split('\n\n')
            : null;
        return SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (isLast) {
                      _removeTutorialOverlay();
                    } else {
                      setState(() {
                        _tutorialStep++;
                        _showTutorialStep();
                      });
                    }
                  },
                ),
              ),
              if (!isIntroStep && highlightRect != null)
                IgnorePointer(
                  child: CustomPaint(
                    size: size,
                    painter: _DictionaryTutorialBarrierPainter(
                      barrierColor: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                      highlightRect: highlightRect!,
                      highlightRadius: 8,
                    ),
                  ),
                ),
              if (isIntroStep)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              if (isIntroStep || tooltipTop != null || tooltipBottom != null)
                Positioned(
                  left: tooltipLeft ?? 16.0,
                  top: tooltipBottom == null ? tooltipTop : null,
                  bottom: tooltipBottom,
                  right: tooltipRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tooltipRight != null ? size.width - 48 : 280),
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(12),
                      color: Theme.of(overlayContext).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (introParts != null && introParts.length >= 2) ...[
                              Text(
                                introParts[0],
                                style: Theme.of(overlayContext).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                introParts.sublist(1).join('\n\n'),
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            ] else
                              Text(
                                message,
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (step > 0)
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _tutorialStep--;
                                        _showTutorialStep();
                                      });
                                    },
                                    child: const Text('Previous'),
                                  ),
                                if (step > 0) const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () {
                                    if (isLast) {
                                      _removeTutorialOverlay();
                                    } else {
                                      setState(() {
                                        _tutorialStep++;
                                        _showTutorialStep();
                                      });
                                    }
                                  },
                                  child: Text(isLast ? 'Done' : 'Next'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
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
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        // Show loading state only on initial load (not when refreshing)
        if (_controller.isLoading && !_controller.isRefreshing) {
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

        return Scaffold(
          key: _scaffoldKey,
          body: GestureDetector(
            onTap: () {
              // Dismiss keyboard when tapping outside text fields
              FocusScope.of(context).unfocus();
            },
            child: Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _controller.refresh,
                  child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                // Screen header (only shown on screens > 600px)
                SliverToBoxAdapter(
                  child: const ScreenHeader(
                    title: 'Dictionary',
                    description: 'Browse and manage your vocabulary. Search, filter, and organize your flashcards by topic, language, and more.',
                    icon: Icons.book_rounded,
                  ),
                ),
                // Title + counters inline, info button far right
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 4.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.book_rounded,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Dictionary',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _buildPhraseCountText(),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(
                            Icons.info_outline,
                            size: 20,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                          onPressed: _startDictionaryTutorial,
                          style: IconButton.styleFrom(
                            padding: const EdgeInsets.all(4),
                            minimumSize: const Size(32, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          tooltip: 'How to use the Dictionary',
                        ),
                      ],
                    ),
                  ),
                ),
                // Paired dictionary items
                if (_controller.filteredItems.isNotEmpty)
                  SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final screenWidth = MediaQuery.of(context).size.width;
                      final isWideScreen = screenWidth >= 1024;
                      if (isWideScreen) {
                        // Big screens: 2 cards per row
                        final itemCount = _controller.filteredItems.length;
                        final rowCount = (itemCount + 1) ~/ 2;
                        return SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final firstIndex = index * 2;
                              final secondIndex = firstIndex + 1;
                              final hasSecond = secondIndex < itemCount;
                              final isFirstCard = firstIndex == 0;
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 0),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _buildDictionaryItem(
                                        _controller.filteredItems[firstIndex],
                                        isFirstCard: isFirstCard,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: hasSecond
                                          ? _buildDictionaryItem(
                                              _controller.filteredItems[secondIndex],
                                              isFirstCard: false,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              );
                            },
                            childCount: rowCount,
                          ),
                        );
                      } else {
                        // Small screens: 1 card per row
                        return SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = _controller.filteredItems[index];
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                child: _buildDictionaryItem(item, isFirstCard: index == 0),
                              );
                            },
                            childCount: _controller.filteredItems.length,
                          ),
                        );
                      }
                    },
                  ),
                // Empty state
                if (_controller.filteredItems.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _controller.searchQuery.isNotEmpty
                        ? const DictionaryEmptySearchState()
                        : const DictionaryEmptyState(),
                  ),
                // Loading more indicator
                if (_controller.isLoadingMore)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ),
                // Bottom padding for FAB buttons
                SliverToBoxAdapter(
                  child: SizedBox(height: 16 + MediaQuery.of(context).padding.bottom),
                ),
              ],
                  ),
                ),
              // FAB buttons positioned at bottom (export visible to subscribers only)
              Positioned(
                right: 12,
                bottom: MediaQuery.of(context).padding.bottom + 12,
                child: DictionaryFabButtons(
                  filterButtonKey: _filterButtonKey,
                  generateButtonKey: _tutorialGenerateKey,
                  exportButtonKey: _tutorialExportKey,
                  onFilteringPressed: () => showFilteringMenu(context),
                  showGenerateFab: _generatePreviewCardCount != null && _generatePreviewCardCount! > 0,
                  onGenerateLemmasPressed: () => openGenerateLemmasDrawer(context),
                  onExportPressed: context.watch<AuthProvider>().currentUser?.isSubscriber == true
                      ? () => showExportDrawer(context)
                      : null,
                  isLoadingConcepts: _isLoadingConcepts,
                  isLoadingExport: _isLoadingExport,
                ),
              ),
            ],
          ),
        ),
      );
      },
    );
  }

  Widget _buildDictionaryItem(PairedDictionaryItem item, {bool isFirstCard = false}) {
    return DictionaryItemWidget(
      item: item,
      sourceLanguageCode: _controller.sourceLanguageCode,
      targetLanguageCode: _controller.targetLanguageCode,
      languageVisibility: _languageVisibilityManager.languageVisibility,
      languagesToShow: _languageVisibilityManager.languagesToShow,
      showDescription: _showDescription,
      showExtraInfo: _showExtraInfo,
      showImage: _showConceptInfo,
      showConceptInfo: _showConceptInfo,
      showActionButtons: _showConceptInfo,
      allItems: _controller.filteredItems,
      onTap: () => _handlersHelper.handleItemTap(item),
      onEdit: () => _handlersHelper.handleEdit(item, null),
      onDelete: () => _handlersHelper.handleDelete(item),
      onItemUpdated: (updatedItem) => _handleItemUpdated(updatedItem),
      currentUserId: _controller.currentUser?.id,
      tutorialCardKey: isFirstCard ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey: isFirstCard ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isFirstCard ? _tutorialLemmasKey : null,
    );
  }

  String _buildPhraseCountText() {
    // Always show total concepts count (doesn't change during search)
    final totalConcepts = _controller.totalConceptCount ?? 0;
    
    // Get filtered count (number of concepts with filters applied)
    final filteredLemmas = _controller.totalItems;
    
    return '$totalConcepts ${totalConcepts == 1 ? 'concept' : 'concepts'} • $filteredLemmas filtered';
  }

}

class _DictionaryTutorialBarrierPainter extends CustomPainter {
  final Color barrierColor;
  final Rect highlightRect;
  final double highlightRadius;

  _DictionaryTutorialBarrierPainter({
    required this.barrierColor,
    required this.highlightRect,
    required this.highlightRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(highlightRect, Radius.circular(highlightRadius)),
      );
    final path = Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant _DictionaryTutorialBarrierPainter oldDelegate) =>
      oldDelegate.highlightRect != highlightRect ||
      oldDelegate.barrierColor != barrierColor;
}

