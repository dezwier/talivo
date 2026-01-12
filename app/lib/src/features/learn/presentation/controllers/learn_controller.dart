import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

class LearnController extends ChangeNotifier with BaseFilterStateMixin implements FilterState {
  final AuthProvider _authProvider;
  List<Map<String, dynamic>> _concepts = []; // List of concepts, each with learning_lemma and native_lemma
  List<Exercise> _exercises = []; // List of exercises generated from concepts
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _errorMessage;
  String? _learningLanguage;
  String? _nativeLanguage;
  
  // Counts for cascading display
  int _totalConceptsCount = 0;
  int _filteredConceptsCount = 0;
  int _conceptsWithBothLanguagesCount = 0;
  int _conceptsWithoutCardsCount = 0;
  int _dueCardsCount = 0;
  
  // Lesson state
  bool _isLessonActive = false;
  int _currentLessonIndex = 0; // Now tracks exercise index
  int _cardsToLearn = 10; // Number of cards to learn (fixed at 10)
  bool _showReportCard = false;
  String _cardMode = 'auto'; // 'auto', 'new', or 'learned' - auto picks due cards first, then new
  
  // Performance tracking
  List<ExercisePerformance> _exercisePerformances = [];
  Map<String, DateTime> _exerciseStartTimes = {}; // Map exercise ID to start time
  
  // Filter state
  Set<int> _selectedTopicIds = {};
  bool _showLemmasWithoutTopic = true;
  Set<String> _selectedLevels = {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'};
  Set<String> _selectedPartOfSpeech = {
    'Noun', 'Verb', 'Adjective', 'Adverb', 'Pronoun', 'Preposition', 
    'Conjunction', 'Determiner / Article', 'Interjection', 'Numeral'
  };
  bool _includeLemmas = false;
  bool _includePhrases = true;
  bool _hasImages = true;
  bool _hasNoImages = true;
  bool _hasAudio = true;
  bool _hasNoAudio = true;
  bool _isComplete = true;
  bool _isIncomplete = true;
  Set<int> _selectedLeitnerBins = {}; // Will be populated with available bins
  Set<String> _selectedLearningStatus = {'new', 'due', 'learned'}; // All enabled by default
  List<int> _availableBins = []; // Available bins from Leitner distribution
  
  // Track previous user ID to detect login
  int? _previousUserId;
  
  LearnController(this._authProvider) {
    // Initialize previous user ID
    _previousUserId = _authProvider.currentUser?.id;
    // Listen to auth provider changes
    _authProvider.addListener(_onAuthChanged);
  }
  
  void _onAuthChanged() {
    // Track previous user ID to detect login
    final previousUserId = _previousUserId;
    final currentUser = _authProvider.currentUser;
    final currentUserId = currentUser?.id;
    
    // Update user-dependent state when auth changes
    _updateUserDependentState();
    
    // If user just logged in (was null, now not null), reset filters to default
    if (previousUserId == null && currentUserId != null) {
      resetFiltersToDefault();
    }
    
    // Update previous user ID for next change
    _previousUserId = currentUserId;
    
    notifyListeners();
  }
  
  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null && user.langLearning != null && user.langLearning!.isNotEmpty) {
      _learningLanguage = user.langLearning;
      _nativeLanguage = user.langNative;
      
      // Initialize all bins by default if empty
      if (_selectedLeitnerBins.isEmpty) {
        final maxBins = user.leitnerMaxBins;
        _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
      }
    } else {
      _learningLanguage = null;
      _nativeLanguage = null;
    }
  }
  
  /// Reset all filters to default values (everything on except lemmas)
  void resetFiltersToDefault() {
    // Reset lemmas/phrases: lemmas off, phrases on
    _includeLemmas = false;
    _includePhrases = true;
    
    // Reset include with filters: all on
    _hasImages = true;
    _hasNoImages = true;
    _hasAudio = true;
    _hasNoAudio = true;
    _isComplete = true;
    _isIncomplete = true;
    
    // Reset topic filter: all topics (empty set means all)
    _selectedTopicIds = {};
    _showLemmasWithoutTopic = true;
    
    // Reset level filter: all levels
    _selectedLevels = {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'};
    
    // Reset part of speech filter: all POS
    _selectedPartOfSpeech = {
      'Noun', 'Verb', 'Adjective', 'Adverb', 'Pronoun', 'Preposition', 
      'Conjunction', 'Determiner / Article', 'Interjection', 'Numeral'
    };
    
    // Reset leitner bins: all bins (will be set based on user's maxBins)
    final user = _authProvider.currentUser;
    if (user != null) {
      final maxBins = user.leitnerMaxBins;
      _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    }
    
    // Reset learning status: all statuses
    _selectedLearningStatus = {'new', 'due', 'learned'};
    
    // Notify listeners (don't reload cards automatically - user needs to press Generate Workout)
    notifyListeners();
  }
  
  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
  
  // Getters
  User? get currentUser => _authProvider.currentUser;
  List<Map<String, dynamic>> get concepts => _concepts; // List of concepts with both lemmas
  List<Exercise> get exercises => _exercises; // List of exercises
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  String? get errorMessage => _errorMessage;
  String? get learningLanguage => _learningLanguage;
  String? get nativeLanguage => _nativeLanguage;
  
  // Count getters
  int get totalConceptsCount => _totalConceptsCount;
  int get filteredConceptsCount => _filteredConceptsCount;
  int get conceptsWithBothLanguagesCount => _conceptsWithBothLanguagesCount;
  int get conceptsWithoutCardsCount => _conceptsWithoutCardsCount;
  int get dueCardsCount => _dueCardsCount;
  
  // Lesson state getters
  bool get isLessonActive => _isLessonActive;
  int get currentLessonIndex => _currentLessonIndex;
  int get cardsToLearn => _cardsToLearn;
  bool get showReportCard => _showReportCard;
  String get cardMode => _cardMode;
  // Computed getters for backward compatibility with UI
  bool get includeNewCards => _cardMode == 'new';
  bool get includeLearnedCards => _cardMode == 'learned';
  
  // Performance tracking getters
  List<ExercisePerformance> get exercisePerformances => List.unmodifiable(_exercisePerformances);
  
  // FilterState interface implementation
  @override
  Set<int> get selectedTopicIds => _selectedTopicIds;
  
  @override
  bool get showLemmasWithoutTopic => _showLemmasWithoutTopic;
  
  @override
  Set<String> get selectedLevels => _selectedLevels;
  
  @override
  Set<String> get selectedPartOfSpeech => _selectedPartOfSpeech;
  
  @override
  bool get includeLemmas => _includeLemmas;
  
  @override
  bool get includePhrases => _includePhrases;
  
  @override
  bool get hasImages => _hasImages;
  
  @override
  bool get hasNoImages => _hasNoImages;
  
  @override
  bool get hasAudio => _hasAudio;
  
  @override
  bool get hasNoAudio => _hasNoAudio;
  
  @override
  bool get isComplete => _isComplete;
  
  @override
  bool get isIncomplete => _isIncomplete;

  @override
  Set<int> get selectedLeitnerBins => _selectedLeitnerBins;

  @override
  Set<String> get selectedLearningStatus => _selectedLearningStatus;
  
  /// Initialize the controller and load user
  Future<void> initialize() async {
    _updateUserDependentState();
    // Use _learningLanguage which is set by _updateUserDependentState()
    // This ensures we're using the correct value even if user data loads asynchronously
    if (_authProvider.currentUser != null && _learningLanguage != null && _learningLanguage!.isNotEmpty) {
      await loadNewCards(cardMode: 'auto'); // Use auto mode to pick due cards first
    } else {
      _isLoading = false;
      // Only set error message if user is logged in but missing language
      // When logged out, allow UI to render with empty state
      if (_authProvider.currentUser != null) {
        _errorMessage = 'Please set your learning language in Profile settings';
      } else {
        _errorMessage = null;
      }
      notifyListeners();
    }
  }
  
  /// Refresh user data (called when auth state changes)
  Future<void> refreshUser() async {
    _updateUserDependentState();
    // If we now have a learning language but were showing an error, try to load cards
    if (_authProvider.currentUser != null && _learningLanguage != null && _learningLanguage!.isNotEmpty) {
      if (_errorMessage == 'Please set your learning language in Profile settings') {
        _errorMessage = null;
        _isLoading = true;
        notifyListeners();
        await loadNewCards(cardMode: 'auto'); // Use auto mode to pick due cards first
      }
    }
    notifyListeners();
  }
  
  /// Batch update filters (without reloading cards - cards are only loaded when Generate Workout is pressed)
  void batchUpdateFilters({
    Set<int>? topicIds,
    bool? showLemmasWithoutTopic,
    Set<String>? levels,
    Set<String>? partOfSpeech,
    bool? includeLemmas,
    bool? includePhrases,
    bool? hasImages,
    bool? hasNoImages,
    bool? hasAudio,
    bool? hasNoAudio,
    bool? isComplete,
    bool? isIncomplete,
    Set<int>? leitnerBins,
    Set<String>? learningStatus,
  }) {
    bool hasChanges = false;
    
    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      hasChanges = true;
    }
    if (showLemmasWithoutTopic != null && _showLemmasWithoutTopic != showLemmasWithoutTopic) {
      _showLemmasWithoutTopic = showLemmasWithoutTopic;
      hasChanges = true;
    }
    if (levels != null && _selectedLevels != levels) {
      _selectedLevels = levels;
      hasChanges = true;
    }
    if (partOfSpeech != null && _selectedPartOfSpeech != partOfSpeech) {
      _selectedPartOfSpeech = partOfSpeech;
      hasChanges = true;
    }
    if (includeLemmas != null && _includeLemmas != includeLemmas) {
      _includeLemmas = includeLemmas;
      hasChanges = true;
    }
    if (includePhrases != null && _includePhrases != includePhrases) {
      _includePhrases = includePhrases;
      hasChanges = true;
    }
    if (hasImages != null && _hasImages != hasImages) {
      _hasImages = hasImages;
      hasChanges = true;
    }
    if (hasNoImages != null && _hasNoImages != hasNoImages) {
      _hasNoImages = hasNoImages;
      hasChanges = true;
    }
    if (hasAudio != null && _hasAudio != hasAudio) {
      _hasAudio = hasAudio;
      hasChanges = true;
    }
    if (hasNoAudio != null && _hasNoAudio != hasNoAudio) {
      _hasNoAudio = hasNoAudio;
      hasChanges = true;
    }
    if (isComplete != null && _isComplete != isComplete) {
      _isComplete = isComplete;
      hasChanges = true;
    }
    if (isIncomplete != null && _isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
      hasChanges = true;
    }
    if (leitnerBins != null && _selectedLeitnerBins != leitnerBins) {
      _selectedLeitnerBins = leitnerBins;
      hasChanges = true;
    }
    if (learningStatus != null && _selectedLearningStatus != learningStatus) {
      _selectedLearningStatus = learningStatus;
      hasChanges = true;
    }
    
    if (hasChanges) {
      notifyListeners();
      // Don't call loadNewCards() here - only update when Generate Workout button is pressed
    }
  }
  
  /// Get effective topic IDs to pass to API
  List<int>? getEffectiveTopicIds() {
    if (_selectedTopicIds.isEmpty) {
      return null;
    }
    return _selectedTopicIds.toList();
  }
  
  // getEffectiveLevels and getEffectivePartOfSpeech are now provided by BaseFilterStateMixin
  
  // getEffectiveHasImages, getEffectiveHasAudio, getEffectiveIsComplete are now provided by BaseFilterStateMixin

  /// Set available bins from Leitner distribution
  void setAvailableBins(List<int> bins) {
    _availableBins = bins;
    // If selected bins is empty, initialize with all bins (1 to maxBins)
    if (_selectedLeitnerBins.isEmpty) {
      final maxBins = _authProvider.currentUser?.leitnerMaxBins ?? 7;
      _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    }
  }

  /// Get effective leitner_bins filter (comma-separated string, or null if all bins selected)
  /// Convenience method that gets maxBins from auth provider
  String? getEffectiveLeitnerBinsForUser() {
    final maxBins = _authProvider.currentUser?.leitnerMaxBins ?? 7;
    return getEffectiveLeitnerBins(maxBins);
  }

  // getEffectiveLearningStatus is now provided by BaseFilterStateMixin
  
  /// Load new cards based on current filters
  /// Automatically picks due cards first, then new cards (4 lemmas) if no due cards available
  Future<void> loadNewCards({
    bool isRefresh = false,
    String? cardMode,
  }) async {
    // Use provided cardMode or current one, but handle 'auto' mode
    final requestedMode = cardMode ?? _cardMode;
    final isAutoMode = requestedMode == 'auto' || requestedMode.isEmpty;
    
    if (_authProvider.currentUser == null || _learningLanguage == null) {
      _isLoading = false;
      _isRefreshing = false;
      _errorMessage = 'Please set your learning language in Profile settings';
      notifyListeners();
      return;
    }
    
    if (isRefresh) {
      _isRefreshing = true;
      _isLoading = false; // Ensure isLoading is false when refreshing
    } else {
      _isLoading = true;
      _isRefreshing = false; // Ensure isRefreshing is false when loading
    }
    _errorMessage = null;
    notifyListeners();
    
    try {
      Map<String, dynamic> result;
      String effectiveMode;
      
      if (isAutoMode) {
        // First, try to get due cards (learned mode)
        result = await LearnService.getNewCards(
          userId: _authProvider.currentUser!.id,
          language: _learningLanguage!,
          nativeLanguage: _authProvider.currentUser!.langNative,
          maxN: _cardsToLearn,
          includeLemmas: _includeLemmas,
          includePhrases: _includePhrases,
          topicIds: getEffectiveTopicIds(),
          includeWithoutTopic: _showLemmasWithoutTopic,
          levels: getEffectiveLevels(),
          partOfSpeech: getEffectivePartOfSpeech(),
          hasImages: getEffectiveHasImages(),
          hasAudio: getEffectiveHasAudio(),
          isComplete: getEffectiveIsComplete(),
          includeWithUserLemma: true, // Try learned cards first
          includeWithoutUserLemma: false,
          leitnerBins: getEffectiveLeitnerBinsForUser(),
          learningStatus: getEffectiveLearningStatus(),
        );
        
        // Check if we got due cards
        final dueConceptIds = result['due_concept_ids'] as List<dynamic>?;
        final hasDueCards = dueConceptIds != null && dueConceptIds.isNotEmpty && 
                           result['concepts'] != null && 
                           (result['concepts'] as List).isNotEmpty;
        
        if (hasDueCards) {
          // Use due cards (learned mode)
          effectiveMode = 'learned';
          _cardMode = 'learned';
        } else {
          // No due cards, get new cards (4 lemmas)
          result = await LearnService.getNewCards(
            userId: _authProvider.currentUser!.id,
            language: _learningLanguage!,
            nativeLanguage: _authProvider.currentUser!.langNative,
            maxN: 4, // 4 lemmas for new cards
            includeLemmas: _includeLemmas,
            includePhrases: _includePhrases,
            topicIds: getEffectiveTopicIds(),
            includeWithoutTopic: _showLemmasWithoutTopic,
            levels: getEffectiveLevels(),
            partOfSpeech: getEffectivePartOfSpeech(),
            hasImages: getEffectiveHasImages(),
            hasAudio: getEffectiveHasAudio(),
            isComplete: getEffectiveIsComplete(),
            includeWithUserLemma: false,
            includeWithoutUserLemma: true, // Get new cards
            leitnerBins: getEffectiveLeitnerBinsForUser(),
            learningStatus: getEffectiveLearningStatus(),
          );
          effectiveMode = 'new';
          _cardMode = 'new';
        }
      } else {
        // Use explicit mode
        final includeNewCards = requestedMode == 'new';
        final includeLearnedCards = requestedMode == 'learned';
        effectiveMode = requestedMode;
        _cardMode = requestedMode;
        
        // New cards should always be 4, learned cards should use _cardsToLearn (10)
        final maxN = includeNewCards ? 4 : _cardsToLearn;
        
        result = await LearnService.getNewCards(
          userId: _authProvider.currentUser!.id,
          language: _learningLanguage!,
          nativeLanguage: _authProvider.currentUser!.langNative,
          maxN: maxN,
          includeLemmas: _includeLemmas,
          includePhrases: _includePhrases,
          topicIds: getEffectiveTopicIds(),
          includeWithoutTopic: _showLemmasWithoutTopic,
          levels: getEffectiveLevels(),
          partOfSpeech: getEffectivePartOfSpeech(),
          hasImages: getEffectiveHasImages(),
          hasAudio: getEffectiveHasAudio(),
          isComplete: getEffectiveIsComplete(),
          includeWithUserLemma: includeLearnedCards,
          includeWithoutUserLemma: includeNewCards,
          leitnerBins: getEffectiveLeitnerBinsForUser(),
          learningStatus: getEffectiveLearningStatus(),
        );
      }
      
      _isLoading = false;
      _isRefreshing = false;
      
      if (result['success'] == true) {
        final conceptsList = result['concepts'] as List<dynamic>?;
        _concepts = conceptsList?.map((concept) => concept as Map<String, dynamic>).toList() ?? [];
        _nativeLanguage = result['native_language'] as String?;
        _totalConceptsCount = result['total_concepts_count'] as int? ?? 0;
        _filteredConceptsCount = result['filtered_concepts_count'] as int? ?? 0;
        _conceptsWithBothLanguagesCount = result['concepts_with_both_languages_count'] as int? ?? 0;
        _conceptsWithoutCardsCount = result['concepts_without_cards_count'] as int? ?? 0;
        
        // Get due cards count from the response (total count before limiting by max_n)
        _dueCardsCount = result['due_cards_count'] as int? ?? 0;
        
        // Get due concept IDs from the response (if available) for exercise generation
        final dueConceptIds = result['due_concept_ids'] as List<dynamic>?;
        
        _errorMessage = null;
        
        // Generate exercises from concepts using backend API
        if (_concepts.isNotEmpty) {
          final dueConceptIdsList = dueConceptIds?.map((id) => id as int).toList();
          
          final exercisesResult = await LearnService.generateExercises(
            concepts: _concepts,
            cardMode: effectiveMode,
            dueConceptIds: dueConceptIdsList,
          );
          
          if (exercisesResult['success'] == true) {
            final exercisesList = exercisesResult['exercises'] as List<dynamic>?;
            _exercises = exercisesList?.map((exercise) {
              // Convert exercise map to Exercise object
              final exerciseMap = exercise as Map<String, dynamic>;
              return Exercise(
                id: exerciseMap['id'] as String,
                type: ExerciseType.values.firstWhere(
                  (e) => e.apiValue == exerciseMap['type'] as String,
                  orElse: () => ExerciseType.discovery,
                ),
                concept: exerciseMap['concept'] as Map<String, dynamic>,
                exerciseData: exerciseMap['exerciseData'] as Map<String, dynamic>?,
              );
            }).toList() ?? [];
          } else {
            // If exercise generation fails, log error but don't block the UI
            // User can still see concepts, just won't have exercises
            _exercises = [];
            _errorMessage = exercisesResult['message'] as String? ?? 'Failed to generate exercises';
          }
        } else {
          _exercises = [];
        }
        
        // Don't set error message when no concepts found - just show 0 counters
        // The UI will handle disabling the start button when cardCount is 0
        
        // Reset lesson state when new cards are loaded
        _isLessonActive = false;
        _currentLessonIndex = 0;
        _showReportCard = false;
        _exercisePerformances.clear();
        _exerciseStartTimes.clear();
      } else {
        // On error during refresh, keep old concepts if we had them
        if (!isRefresh || _concepts.isEmpty) {
          _concepts = [];
          _exercises = [];
          _nativeLanguage = null;
          _totalConceptsCount = 0;
          _filteredConceptsCount = 0;
          _conceptsWithBothLanguagesCount = 0;
          _conceptsWithoutCardsCount = 0;
          _dueCardsCount = 0;
        }
        _errorMessage = result['message'] as String? ?? 'Failed to load new cards';
        // Reset lesson state on error
        _isLessonActive = false;
        _currentLessonIndex = 0;
        _showReportCard = false;
        _exercisePerformances.clear();
        _exerciseStartTimes.clear();
      }
    } catch (e) {
      _isLoading = false;
      _isRefreshing = false;
      // On error during refresh, keep old concepts if we had them
      if (!isRefresh || _concepts.isEmpty) {
        _concepts = [];
        _exercises = [];
      }
      _errorMessage = 'Error loading new cards: ${e.toString()}';
    }
    
    notifyListeners();
  }
  
  /// Refresh the data - same effect as Generate Lesson button
  /// If settings are provided, use those; otherwise use current controller state
  Future<void> refresh({
    int? cardsToLearn,
    String? cardMode,
  }) async {
    _updateUserDependentState();
    notifyListeners();
    if (_authProvider.currentUser != null && _authProvider.currentUser!.langLearning != null && _authProvider.currentUser!.langLearning!.isNotEmpty) {
      _learningLanguage = _authProvider.currentUser!.langLearning;
    }
    // Use generateWorkout to refresh with provided settings or current settings (same as Generate Lesson button)
    await generateWorkout(
      cardsToLearn: cardsToLearn ?? _cardsToLearn,
      cardMode: cardMode ?? _cardMode,
    );
  }
  
  /// Start the lesson
  void startLesson() {
    if (_exercises.isNotEmpty) {
      _isLessonActive = true;
      _currentLessonIndex = 0;
      _showReportCard = false;
      _exercisePerformances.clear();
      _exerciseStartTimes.clear();
      notifyListeners();
    }
  }
  
  /// Navigate to next exercise
  void nextCard() {
    if (_currentLessonIndex < _exercises.length - 1) {
      _currentLessonIndex++;
      notifyListeners();
    }
  }
  
  /// Navigate to previous exercise
  void previousCard() {
    if (_currentLessonIndex > 0) {
      _currentLessonIndex--;
      notifyListeners();
    }
  }
  
  // Track DB update future so we can wait for it when user clicks "Done"
  Future<void>? _dbUpdateFuture;

  /// Finish the lesson (completed normally - shows report card)
  /// Syncs exercises and user lemma progress to backend
  Future<void> finishLesson() async {
    // Show report card immediately (offline-first approach)
    _showReportCard = true;
    _isLessonActive = false;
    _currentLessonIndex = 0;
    notifyListeners();
    
    // Start DB sync in background (don't await - let it run while report card is shown)
    // Sync to backend if user is logged in and we have exercises
    if (_authProvider.currentUser != null && _exercisePerformances.isNotEmpty) {
      _dbUpdateFuture = _syncLessonToBackend();
    }
  }

  /// Internal method to sync lesson to backend
  Future<void> _syncLessonToBackend() async {
    try {
      // Determine lesson kind from cardMode (will be 'new' or 'learned' after auto mode resolves)
      final kind = _cardMode; // 'new' or 'learned' (auto mode resolves to one of these)
      
      final result = await LessonService.completeLesson(
        userId: _authProvider.currentUser!.id,
        kind: kind,
        performances: _exercisePerformances,
      );
      
      if (result['success'] == true) {
        // Success - lesson synced to backend
        // Notify that lesson is completed so calendar can refresh
        LessonCompletionNotifier().notifyLessonCompleted();
      } else {
        // Error syncing - log but don't block user
        // Note: We don't show an error to the user since report card is already shown
        // In a production app, you might want to queue this for retry
      }
    } catch (e) {
      // Network or other error - log but don't block user
      // Error syncing lesson, but user can continue
    }
  }
  
  /// Dismiss the lesson early (does not show report card)
  /// If saveProgress is true, saves the exercises completed so far
  Future<void> dismissLesson({bool saveProgress = false}) async {
    if (saveProgress && _authProvider.currentUser != null && _exercisePerformances.isNotEmpty) {
      // Save partial progress to backend
      await _syncLessonToBackend();
    }
    
    _showReportCard = false;
    _isLessonActive = false;
    _currentLessonIndex = 0;
    _exercisePerformances.clear();
    _exerciseStartTimes.clear();
    notifyListeners();
  }
  
  /// Dismiss the report card and return to lesson start screen
  /// This should be called after refreshing the learn page data
  void dismissReportCard() {
    _showReportCard = false;
    _dbUpdateFuture = null;
    notifyListeners();
  }

  /// Wait for DB update to complete if it's in progress
  Future<void> waitForDbUpdate() async {
    if (_dbUpdateFuture != null) {
      await _dbUpdateFuture;
    }
  }
  
  /// Start tracking an exercise
  void startExerciseTracking(Exercise exercise) {
    // Only track interactive exercises (not discovery or summary)
    if (exercise.type == ExerciseType.discovery || exercise.type == ExerciseType.summary) {
      return;
    }
    
    // Don't track if already started
    if (_exerciseStartTimes.containsKey(exercise.id)) {
      return;
    }
    
    _exerciseStartTimes[exercise.id] = DateTime.now();
  }
  
  /// Get the full image URL from a relative path
  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }
    
    // Build base URL
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    } else {
      // Otherwise, prepend the API base URL
      final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  /// Complete tracking an exercise
  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) {
    // Only track interactive exercises (not discovery or summary)
    if (exercise.type == ExerciseType.discovery || exercise.type == ExerciseType.summary) {
      return;
    }
    
    final startTime = _exerciseStartTimes[exercise.id];
    // Clear the start time so if the exercise is done again, it gets a fresh start time
    _exerciseStartTimes.remove(exercise.id);
    
    final endTime = DateTime.now();
    final actualStartTime = startTime ?? endTime;
    final conceptId = exercise.concept['id'] ?? exercise.concept['concept_id'];
    
    // Get concept term/translation from learning_lemma
    String? conceptTerm;
    int? learningLemmaId;
    String? learningAudioPath;
    String? learningLanguageCode;
    String? learningTerm;
    
    final learningLemma = exercise.concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma != null) {
      conceptTerm = learningLemma['translation'] as String?;
      learningLemmaId = learningLemma['id'] as int?;
      learningAudioPath = learningLemma['audio_path'] as String?;
      learningLanguageCode = learningLemma['language_code'] as String?;
      learningTerm = learningLemma['translation'] as String?;
    }
    // Fallback to concept term if translation not available
    if (conceptTerm == null || conceptTerm.isEmpty) {
      conceptTerm = exercise.concept['term'] as String?;
    }
    
    // Get concept image URL
    final imageUrl = exercise.concept['image_url'] as String?;
    final conceptImageUrl = _getImageUrl(imageUrl);
    
    // Always add a new performance entry to track each completion separately
    // This allows tracking multiple completions of the same exercise
    final performance = ExercisePerformance(
      exerciseId: exercise.id,
      conceptId: conceptId,
      exerciseType: exercise.type,
      conceptTerm: conceptTerm,
      conceptImageUrl: conceptImageUrl,
      learningLemmaId: learningLemmaId,
      learningAudioPath: learningAudioPath,
      learningLanguageCode: learningLanguageCode,
      learningTerm: learningTerm,
      startTime: actualStartTime,
      endTime: endTime,
      outcome: outcome,
      hintCount: hintCount ?? 0,
      failureReason: failureReason,
    );
    
    // Add new performance (don't update existing, track each completion separately)
    _exercisePerformances.add(performance);
    
    notifyListeners();
  }
  
  /// Update the number of cards to learn (without loading cards)
  void setCardsToLearn(int count) {
    if (count != _cardsToLearn && count > 0) {
      _cardsToLearn = count;
      notifyListeners();
    }
  }
  
  /// Generate workout with specified parameters
  Future<void> generateWorkout({
    required int cardsToLearn,
    required String cardMode,
  }) async {
    _cardsToLearn = cardsToLearn;
    // For 'auto' mode, we'll determine the actual mode in loadNewCards
    // For explicit modes, set it here
    if (cardMode != 'auto') {
      _cardMode = cardMode;
    }
    await loadNewCards(
      isRefresh: true, // Use refresh mode to avoid showing big spinner
      cardMode: cardMode,
    );
  }
}

