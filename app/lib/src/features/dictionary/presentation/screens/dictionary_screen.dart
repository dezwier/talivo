import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_empty_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_error_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_search_bar.dart';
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
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'helpers/dictionary_screen_data_helper.dart';
import 'helpers/dictionary_screen_export_helper.dart';
import 'helpers/dictionary_screen_generate_lemma_helper.dart';
import 'helpers/dictionary_screen_generate_image_helper.dart';
import 'helpers/dictionary_screen_generate_audio_helper.dart';
import 'helpers/dictionary_screen_handlers_helper.dart';

class DictionaryScreen extends StatefulWidget {
  final int? topicId; // Optional topic ID to filter by

  const DictionaryScreen({
    super.key,
    this.topicId,
  });

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
  late final CardGenerationState _cardGenerationState;
  late final LanguageVisibilityManager _languageVisibilityManager;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _filterButtonKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Timer? _scrollDebounceTimer;
  
  // Filter state
  bool _showDescription = true;
  bool _showExtraInfo = true;
  bool _showConceptInfo = true; // Controls images, concept info, and action buttons
  List<Language> _allLanguages = [];
  List<Topic> _allTopics = [];
  bool _isLoadingTopics = false;
  bool _isLoadingConcepts = false; // Loading state for the button
  bool _isLoadingExport = false; // Loading state for export
  
  // Track retrieving state per item/language combination
  final Map<String, bool> _retrievingLemmas = {}; // Key: '${conceptId}_${languageCode}'
  
  // Track previous user ID to detect login
  int? _previousUserId;
  
  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  // Helper instances
  late final DictionaryScreenDataHelper _dataHelper;
  late final DictionaryScreenExportHelper _exportHelper;
  late final DictionaryScreenGenerateLemmaHelper _generateLemmaHelper;
  late final DictionaryScreenGenerateImageHelper _generateImageHelper;
  late final DictionaryScreenGenerateAudioHelper _generateAudioHelper;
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
    
    _generateImageHelper = DictionaryScreenGenerateImageHelper(
      controller: _controller,
      cardGenerationState: _cardGenerationState,
      getIsLoadingConcepts: () => _isLoadingConcepts,
      setIsLoadingConcepts: (value) => setState(() => _isLoadingConcepts = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
    );
    
    _generateAudioHelper = DictionaryScreenGenerateAudioHelper(
      controller: _controller,
      cardGenerationState: _cardGenerationState,
      getIsLoadingConcepts: () => _isLoadingConcepts,
      setIsLoadingConcepts: (value) => setState(() => _isLoadingConcepts = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
    );
    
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
    
    _controller.initialize();
    
    // Initialize previous user ID
    _previousUserId = authProvider.currentUser?.id;
    
    // Apply topic filter if topicId is provided
    if (widget.topicId != null) {
      // Set topic filter after initialization
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _controller.batchUpdateFilters(
          topicIds: {widget.topicId!},
          showLemmasWithoutTopic: false, // Only show items with this topic
        );
      });
    }
    
    _scrollController.addListener(_onScroll);
    
    // Load initial data from providers
    _dataHelper.loadLanguages();
    _dataHelper.loadTopics();
    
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
    
    // Load existing task state and start polling
    _cardGenerationState.loadExistingTaskState().then((_) {
      _cardGenerationState.startProgressPolling(_onCardGenerationComplete);
    });
    
    // Prevent search field from requesting focus automatically
    // It can only get focus when user explicitly taps it
    _searchFocusNode.canRequestFocus = false;
    
    // Reset canRequestFocus when focus is lost, but with a delay
    // to allow the TextField to properly handle the unfocus
    _searchFocusNode.addListener(() {
      if (!_searchFocusNode.hasFocus) {
        // Delay reset to allow TextField to complete its unfocus handling
        Future.delayed(const Duration(milliseconds: 100), () {
          if (mounted && !_searchFocusNode.hasFocus) {
            _searchFocusNode.canRequestFocus = false;
          }
        });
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
  
  void _onAuthChanged() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;
    
    // Detect login (was null, now not null)
    final wasLoggedOut = _previousUserId == null;
    final isNowLoggedIn = currentUserId != null;
    
    // If user just logged in, reset language visibility settings
    if (wasLoggedOut && isNowLoggedIn) {
      if (_allLanguages.isNotEmpty) {
        // Reset visibility settings with native and learning languages enabled
        // Use forceReset=true to allow resetting even if already initialized
        final sourceCode = currentUser?.langNative;
        final targetCode = currentUser?.langLearning;
        
        _languageVisibilityManager.initializeForLoggedInUser(
          _allLanguages,
          sourceCode,
          targetCode,
          forceReset: true,
        );
        
        // Update controller's visible language codes to reflect the change
        final visibleCodes = _languageVisibilityManager.getVisibleLanguageCodes();
        _controller.setVisibleLanguageCodes(visibleCodes);
        _controller.setLanguageCodes(visibleCodes);
        
        // Clear the flag since we've reset
        _needsResetOnLogin = false;
      } else {
        // Languages aren't loaded yet, set flag to reset when they load
        _needsResetOnLogin = true;
      }
    } else if (!isNowLoggedIn) {
      // User logged out, clear the flag
      _needsResetOnLogin = false;
    }
    
    // Update previous user ID for next change
    _previousUserId = currentUserId;
    
    // Reload topics and refresh dictionary when auth state changes
    _dataHelper.loadTopics();
    _controller.refresh();
    
    // Trigger UI update
    if (mounted) {
      setState(() {});
    }
  }
  
  void _onTopicsChanged() {
    // Update topics when provider changes
    _dataHelper.loadTopics();
    // Reload dictionary to reflect any changes in available topics (e.g., newly followed topics)
    // Use refresh mode to avoid showing loading spinner, but still update the data
    _controller.refresh();
  }
  
  void _onLanguagesChanged() {
    // Update languages when provider changes
    _dataHelper.loadLanguages();
  }
  

  @override
  void dispose() {
    _scrollDebounceTimer?.cancel();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _cardGenerationState.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }
  
  void _onCardGenerationComplete() {
    // Refresh dictionary to show new cards
    _controller.refresh();
    _cardGenerationState.clearCurrentConcept();
  }
  
  // Open generate lemmas drawer
  void openGenerateLemmasDrawer(BuildContext context) {
    final visibleLanguages = _languageVisibilityManager.getVisibleLanguageCodes();
    
    if (visibleLanguages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one visible language'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    
    showGenerateLemmasDrawer(
      context: context,
      cardGenerationState: _cardGenerationState,
      onConfirmGenerate: () => _generateLemmaHelper.handleGenerateLemmas(),
      onConfirmGenerateImages: () => _generateImageHelper.handleGenerateImages(),
      onConfirmGenerateAudio: () => _generateAudioHelper.handleGenerateAudio(),
      visibleLanguageCodes: visibleLanguages,
    );
  }
  
  void showFilterMenu(BuildContext context) {
    // Get the first visible language for alphabetical sorting
    final firstVisibleLanguage = _languageVisibilityManager.languagesToShow.isNotEmpty 
        ? _languageVisibilityManager.languagesToShow.first 
        : null;
    showVisibilityOptionsSheet(
      context: context,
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
        // Update language filter for search (concepts are no longer filtered by visibility)
        _controller.setLanguageCodes(_languageVisibilityManager.getVisibleLanguageCodes());
        // Update visible languages - this will refresh dictionary and counts
        _controller.setVisibleLanguageCodes(_languageVisibilityManager.getVisibleLanguageCodes());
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
  }
  
  Future<void> _handleRegenerateLemma(PairedDictionaryItem item, String languageCode) async {
    final key = '${item.conceptId}_$languageCode';
    
    // Set loading state
    setState(() {
      _retrievingLemmas[key] = true;
    });

    try {
      // Get concept term and description
      final term = item.conceptTerm ?? item.sourceCard?.translation ?? '';
      final description = item.conceptDescription;

      if (term.isEmpty) {
        if (!mounted) return;
        setState(() {
          _retrievingLemmas[key] = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Concept term is missing'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final result = await FlashcardService.generateLemma(
        term: term,
        targetLanguage: languageCode,
        description: description,
        conceptId: item.conceptId,
      );

      if (!mounted) return;

      // Clear loading state
      setState(() {
        _retrievingLemmas[key] = false;
      });

      if (result['success'] == true) {
        // Refresh the dictionary to get updated data
        await _controller.refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Lemma regenerated for $languageCode'),
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message'] as String? ?? 'Failed to retrieve lemma',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      // Clear loading state
      setState(() {
        _retrievingLemmas[key] = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error retrieving lemma: ${e.toString()}'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
  
  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary list to get updated item
    await _controller.refresh();
  }
  
  void showFilteringMenu(BuildContext context) {
    _handlersHelper.showFilteringMenu();
  }
  
  void showExportDrawer(BuildContext context) {
    _exportHelper.showExportDrawer();
  }

  void _showSearchBar(BuildContext context) {
    // Enable focus for the search field
    _searchFocusNode.canRequestFocus = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 6,
            bottom: MediaQuery.of(context).padding.bottom + 6,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: DictionarySearchBar(
            searchController: _searchController,
            searchFocusNode: _searchFocusNode,
            searchQuery: _controller.searchQuery,
            onSearchChanged: (value) => _controller.setSearchQuery(value),
            onClear: () {
              _searchController.clear();
              _controller.setSearchQuery('');
            },
          ),
        ),
      ),
    ).whenComplete(() {
      // Reset focus prevention after modal closes
      _searchFocusNode.canRequestFocus = false;
      FocusScope.of(context).unfocus();
    });

    // Request focus after the modal is shown
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchFocusNode.requestFocus();
    });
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
                // Concept count at top of cards
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 4.0),
                    child: Text(
                      _buildPhraseCountText(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
                // Paired dictionary items
                if (_controller.filteredItems.isNotEmpty)
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = _controller.filteredItems[index];
                        // Build retrieving state map for this item
                        final retrievingMap = <String, bool>{};
                        for (final langCode in _languageVisibilityManager.languagesToShow) {
                          final key = '${item.conceptId}_$langCode';
                          retrievingMap[langCode] = _retrievingLemmas[key] ?? false;
                        }
                        return DictionaryItemWidget(
                          item: item,
                          sourceLanguageCode: _controller.sourceLanguageCode,
                          targetLanguageCode: _controller.targetLanguageCode,
                          languageVisibility: _languageVisibilityManager.languageVisibility,
                          languagesToShow: _languageVisibilityManager.languagesToShow,
                          showDescription: _showDescription,
                          showExtraInfo: _showExtraInfo,
                          showImage: _showConceptInfo, // Use showConceptInfo for images
                          showConceptInfo: _showConceptInfo,
                          showActionButtons: _showConceptInfo, // Use showConceptInfo for buttons
                          allItems: _controller.filteredItems,
                          onTap: () => _handlersHelper.handleItemTap(item),
                          onEdit: () => _handlersHelper.handleEdit(item),
                          onDelete: () => _handlersHelper.handleDelete(item),
                          onRegenerate: (languageCode) => _handleRegenerateLemma(item, languageCode),
                          onItemUpdated: (updatedItem) => _handleItemUpdated(updatedItem),
                          isRetrieving: retrievingMap,
                          currentUserId: _controller.currentUser?.id,
                        );
                      },
                      childCount: _controller.filteredItems.length,
                    ),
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
              // FAB buttons positioned at bottom
              Positioned(
                right: 12,
                bottom: MediaQuery.of(context).padding.bottom + 12,
                child: DictionaryFabButtons(
                  filterButtonKey: _filterButtonKey,
                  onFilterPressed: () => showFilterMenu(context),
                  onFilteringPressed: () => showFilteringMenu(context),
                  onGenerateLemmasPressed: () => openGenerateLemmasDrawer(context),
                  onExportPressed: () => showExportDrawer(context),
                  onSearchPressed: () => _showSearchBar(context),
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

  String _buildPhraseCountText() {
    // Always show total concepts count (doesn't change during search)
    final totalConcepts = _controller.totalConceptCount ?? 0;
    
    // Get filtered count (number of concepts with filters applied)
    final filteredLemmas = _controller.totalItems;
    
    return '$totalConcepts ${totalConcepts == 1 ? 'concept' : 'concepts'} • $filteredLemmas filtered';
  }

}

