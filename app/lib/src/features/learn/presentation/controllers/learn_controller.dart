import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';

/// Main learn controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing LearnScreen.
class LearnController extends ChangeNotifier implements FilterState {
  final AuthProvider _authProvider;
  final LearnStateController _stateController;
  final LearnFilterController _filterController;
  final LearnLessonController _lessonController;
  
  int? _previousUserId;
  
  LearnController(this._authProvider) 
    : _stateController = LearnStateController(),
      _filterController = LearnFilterController(_authProvider),
      _lessonController = LearnLessonController() {
    
    // Listen to all sub-controllers
    _stateController.addListener(notifyListeners);
    _filterController.addListener(notifyListeners);
    _lessonController.addListener(notifyListeners);
    
    // Initialize
    _previousUserId = _authProvider.currentUser?.id;
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }
  
  void _onAuthChanged() {
    final previousUserId = _previousUserId;
    final currentUserId = _authProvider.currentUser?.id;
    
    _updateUserDependentState();
    
    if (previousUserId == null && currentUserId != null) {
      resetFiltersToDefault();
    }
    
    _previousUserId = currentUserId;
    notifyListeners();
  }
  
  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null && user.langLearning != null && user.langLearning!.isNotEmpty) {
      _stateController.setLearningLanguage(user.langLearning);
      _stateController.setNativeLanguage(user.langNative);
    } else {
      _stateController.setLearningLanguage(null);
      _stateController.setNativeLanguage(null);
    }
  }
  
  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _stateController.removeListener(notifyListeners);
    _filterController.removeListener(notifyListeners);
    _lessonController.removeListener(notifyListeners);
    _stateController.dispose();
    _filterController.dispose();
    _lessonController.dispose();
    super.dispose();
  }
  
  // ============================================================================
  // Getters - delegate to sub-controllers
  // ============================================================================
  
  User? get currentUser => _authProvider.currentUser;
  List<Map<String, dynamic>> get concepts => _stateController.concepts;
  List<Exercise> get exercises => _stateController.exercises;
  bool get isLoading => _stateController.isLoading;
  bool get isRefreshing => _stateController.isRefreshing;
  String? get errorMessage => _stateController.errorMessage;
  String? get learningLanguage => _stateController.learningLanguage;
  String? get nativeLanguage => _stateController.nativeLanguage;
  
  // Count getters
  int get totalConceptsCount => _stateController.totalConceptsCount;
  int get filteredConceptsCount => _stateController.filteredConceptsCount;
  int get conceptsWithBothLanguagesCount => _stateController.conceptsWithBothLanguagesCount;
  int get conceptsWithoutCardsCount => _stateController.conceptsWithoutCardsCount;
  int get dueCardsCount => _stateController.dueCardsCount;
  
  // Lesson state getters
  bool get isLessonActive => _stateController.isLessonActive;
  int get currentLessonIndex => _stateController.currentLessonIndex;
  int get cardsToLearn => _stateController.cardsToLearn;
  bool get showReportCard => _stateController.showReportCard;
  String get cardMode => _stateController.cardMode;
  bool get includeNewCards => _stateController.includeNewCards;
  bool get includeLearnedCards => _stateController.includeLearnedCards;
  
  // Performance tracking getters
  List<ExercisePerformance> get exercisePerformances => _lessonController.exercisePerformances;
  
  // FilterState interface implementation - delegate to filter controller
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLevels => _filterController.selectedLevels;
  @override
  Set<String> get selectedPartOfSpeech => _filterController.selectedPartOfSpeech;
  @override
  bool get includeLemmas => _filterController.includeLemmas;
  @override
  bool get includePhrases => _filterController.includePhrases;
  @override
  bool get hasImages => _filterController.hasImages;
  @override
  bool get hasNoImages => _filterController.hasNoImages;
  @override
  bool get hasAudio => _filterController.hasAudio;
  @override
  bool get hasNoAudio => _filterController.hasNoAudio;
  @override
  bool get isComplete => _filterController.isComplete;
  @override
  bool get isIncomplete => _filterController.isIncomplete;
  @override
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  @override
  Set<String> get selectedLearningStatus => _filterController.selectedLearningStatus;
  
  // ============================================================================
  // Setters - delegate to sub-controllers
  // ============================================================================
  
  void setCardsToLearn(int count) => _stateController.setCardsToLearn(count);
  void setAvailableBins(List<int> bins) => _filterController.setAvailableBins(bins);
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
  }) => _filterController.batchUpdateFilters(
    topicIds: topicIds,
    showLemmasWithoutTopic: showLemmasWithoutTopic,
    levels: levels,
    partOfSpeech: partOfSpeech,
    includeLemmas: includeLemmas,
    includePhrases: includePhrases,
    hasImages: hasImages,
    hasNoImages: hasNoImages,
    hasAudio: hasAudio,
    hasNoAudio: hasNoAudio,
    isComplete: isComplete,
    isIncomplete: isIncomplete,
    leitnerBins: leitnerBins,
    learningStatus: learningStatus,
  );
  
  void resetFiltersToDefault() => _filterController.resetFiltersToDefault();
  
  // ============================================================================
  // Effective filter methods - delegate to filter controller
  // ============================================================================
  
  List<int>? getEffectiveTopicIds() => _filterController.getEffectiveTopicIds();
  String? getEffectiveLeitnerBinsForUser() => _filterController.getEffectiveLeitnerBinsForUser();
  List<String>? getEffectiveLevels() => _filterController.getEffectiveLevels();
  List<String>? getEffectivePartOfSpeech() => _filterController.getEffectivePartOfSpeech();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() => _filterController.getEffectiveLearningStatus();
  
  // ============================================================================
  // Lesson management methods
  // ============================================================================
  
  void startLesson() {
    if (_stateController.exercises.isNotEmpty) {
      _stateController.setLessonActive(true);
      _stateController.setCurrentLessonIndex(0);
      _stateController.setShowReportCard(false);
      _lessonController.clearPerformance();
    }
  }
  
  void nextCard() {
    if (_stateController.currentLessonIndex < _stateController.exercises.length - 1) {
      _stateController.setCurrentLessonIndex(_stateController.currentLessonIndex + 1);
    }
  }
  
  void previousCard() {
    if (_stateController.currentLessonIndex > 0) {
      _stateController.setCurrentLessonIndex(_stateController.currentLessonIndex - 1);
    }
  }
  
  Future<void> finishLesson() async {
    // Show report card immediately (offline-first approach)
    _stateController.setShowReportCard(true);
    _stateController.setLessonActive(false);
    _stateController.setCurrentLessonIndex(0);
    
    // Start DB sync in background (don't await - let it run while report card is shown)
    // Sync to backend if user is logged in and we have exercises
    if (_authProvider.currentUser != null && _lessonController.exercisePerformances.isNotEmpty) {
      final future = _syncLessonToBackend();
      _lessonController.setDbUpdateFuture(future);
    }
  }
  
  Future<void> _syncLessonToBackend() async {
    try {
      // Determine lesson kind from cardMode (will be 'new' or 'learned' after auto mode resolves)
      final kind = _stateController.cardMode; // 'new' or 'learned' (auto mode resolves to one of these)
      
      final result = await LessonService.completeLesson(
        userId: _authProvider.currentUser!.id,
        kind: kind,
        performances: _lessonController.exercisePerformances,
      );
      
      if (result['success'] == true) {
        // Success - lesson synced to backend
        // Notify that lesson is completed so calendar can refresh
        LessonCompletionNotifier().notifyLessonCompleted();
      }
    } catch (e) {
      // Network or other error - log but don't block user
      // Error syncing lesson, but user can continue
    }
  }
  
  Future<void> dismissLesson({bool saveProgress = false}) async {
    if (saveProgress && _authProvider.currentUser != null && _lessonController.exercisePerformances.isNotEmpty) {
      // Save partial progress to backend
      await _syncLessonToBackend();
    }
    
    _stateController.setShowReportCard(false);
    _stateController.setLessonActive(false);
    _stateController.setCurrentLessonIndex(0);
    _lessonController.clearPerformance();
  }
  
  void dismissReportCard() {
    _stateController.setShowReportCard(false);
    _lessonController.clearDbUpdateFuture();
  }
  
  Future<void> waitForDbUpdate() => _lessonController.waitForDbUpdate();
  
  void startExerciseTracking(Exercise exercise) => _lessonController.startExerciseTracking(exercise);
  
  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) => _lessonController.completeExerciseTracking(
    exercise,
    outcome,
    hintCount: hintCount,
    failureReason: failureReason,
  );
  
  // ============================================================================
  // Card loading and workout generation
  // ============================================================================
  
  Future<void> initialize() async {
    _updateUserDependentState();
    // Use learningLanguage which is set by _updateUserDependentState()
    // This ensures we're using the correct value even if user data loads asynchronously
    if (_authProvider.currentUser != null && _stateController.learningLanguage != null && _stateController.learningLanguage!.isNotEmpty) {
      await loadNewCards(cardMode: 'auto'); // Use auto mode to pick due cards first
    } else {
      _stateController.setLoading(false);
      // Only set error message if user is logged in but missing language
      // When logged out, allow UI to render with empty state
      if (_authProvider.currentUser != null) {
        _stateController.setErrorMessage('Please set your learning language in Profile settings');
      } else {
        _stateController.setErrorMessage(null);
      }
    }
  }
  
  Future<void> refreshUser() async {
    _updateUserDependentState();
    // If we now have a learning language but were showing an error, try to load cards
    if (_authProvider.currentUser != null && _stateController.learningLanguage != null && _stateController.learningLanguage!.isNotEmpty) {
      if (_stateController.errorMessage == 'Please set your learning language in Profile settings') {
        _stateController.setErrorMessage(null);
        _stateController.setLoading(true);
        await loadNewCards(cardMode: 'auto'); // Use auto mode to pick due cards first
      }
    }
  }
  
  Future<void> loadNewCards({
    bool isRefresh = false,
    String? cardMode,
  }) async {
    // Use provided cardMode or current one, but handle 'auto' mode
    final requestedMode = cardMode ?? _stateController.cardMode;
    final isAutoMode = requestedMode == 'auto' || requestedMode.isEmpty;
    
    if (_authProvider.currentUser == null || _stateController.learningLanguage == null) {
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      _stateController.setErrorMessage('Please set your learning language in Profile settings');
      return;
    }
    
    if (isRefresh) {
      _stateController.setRefreshing(true);
      _stateController.setLoading(false); // Ensure isLoading is false when refreshing
    } else {
      _stateController.setLoading(true);
      _stateController.setRefreshing(false); // Ensure isRefreshing is false when loading
    }
    _stateController.setErrorMessage(null);
    
    try {
      Map<String, dynamic> result;
      String effectiveMode;
      
      if (isAutoMode) {
        // First, try to get due cards (learned mode)
        result = await LearnService.getNewCards(
          userId: _authProvider.currentUser!.id,
          language: _stateController.learningLanguage!,
          nativeLanguage: _authProvider.currentUser!.langNative,
          maxN: _stateController.cardsToLearn,
          includeLemmas: _filterController.includeLemmas,
          includePhrases: _filterController.includePhrases,
          topicIds: getEffectiveTopicIds(),
          includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
          _stateController.setCardMode('learned');
        } else {
          // No due cards, get new cards (4 lemmas)
          result = await LearnService.getNewCards(
            userId: _authProvider.currentUser!.id,
            language: _stateController.learningLanguage!,
            nativeLanguage: _authProvider.currentUser!.langNative,
            maxN: 4, // 4 lemmas for new cards
            includeLemmas: _filterController.includeLemmas,
            includePhrases: _filterController.includePhrases,
            topicIds: getEffectiveTopicIds(),
            includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
          _stateController.setCardMode('new');
        }
      } else {
        // Use explicit mode
        final includeNewCards = requestedMode == 'new';
        final includeLearnedCards = requestedMode == 'learned';
        effectiveMode = requestedMode;
        _stateController.setCardMode(requestedMode);
        
        // New cards should always be 4, learned cards should use cardsToLearn (10)
        final maxN = includeNewCards ? 4 : _stateController.cardsToLearn;
        
        result = await LearnService.getNewCards(
          userId: _authProvider.currentUser!.id,
          language: _stateController.learningLanguage!,
          nativeLanguage: _authProvider.currentUser!.langNative,
          maxN: maxN,
          includeLemmas: _filterController.includeLemmas,
          includePhrases: _filterController.includePhrases,
          topicIds: getEffectiveTopicIds(),
          includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
      
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      
      if (result['success'] == true) {
        final conceptsList = result['concepts'] as List<dynamic>?;
        final concepts = conceptsList?.map((concept) => concept as Map<String, dynamic>).toList() ?? [];
        _stateController.setConcepts(concepts);
        _stateController.setNativeLanguage(result['native_language'] as String?);
        _stateController.setCounts(
          totalConceptsCount: result['total_concepts_count'] as int? ?? 0,
          filteredConceptsCount: result['filtered_concepts_count'] as int? ?? 0,
          conceptsWithBothLanguagesCount: result['concepts_with_both_languages_count'] as int? ?? 0,
          conceptsWithoutCardsCount: result['concepts_without_cards_count'] as int? ?? 0,
          dueCardsCount: result['due_cards_count'] as int? ?? 0,
        );
        
        // Get due concept IDs from the response (if available) for exercise generation
        final dueConceptIds = result['due_concept_ids'] as List<dynamic>?;
        
        _stateController.setErrorMessage(null);
        
        // Generate exercises from concepts using backend API
        if (concepts.isNotEmpty) {
          final dueConceptIdsList = dueConceptIds?.map((id) => id as int).toList();
          
          final exercisesResult = await LearnService.generateExercises(
            concepts: concepts,
            cardMode: effectiveMode,
            dueConceptIds: dueConceptIdsList,
          );
          
          if (exercisesResult['success'] == true) {
            final exercisesList = exercisesResult['exercises'] as List<dynamic>?;
            final exercises = exercisesList?.map((exercise) {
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
            _stateController.setExercises(exercises);
          } else {
            // If exercise generation fails, log error but don't block the UI
            // User can still see concepts, just won't have exercises
            _stateController.setExercises([]);
            _stateController.setErrorMessage(exercisesResult['message'] as String? ?? 'Failed to generate exercises');
          }
        } else {
          _stateController.setExercises([]);
        }
        
        // Reset lesson state when new cards are loaded
        _stateController.resetLessonState();
        _lessonController.clearPerformance();
      } else {
        // On error during refresh, keep old concepts if we had them
        if (!isRefresh || _stateController.concepts.isEmpty) {
          _stateController.clearConceptsAndExercises();
          _stateController.setNativeLanguage(null);
          _stateController.setCounts(
            totalConceptsCount: 0,
            filteredConceptsCount: 0,
            conceptsWithBothLanguagesCount: 0,
            conceptsWithoutCardsCount: 0,
            dueCardsCount: 0,
          );
        }
        _stateController.setErrorMessage(result['message'] as String? ?? 'Failed to load new cards');
        // Reset lesson state on error
        _stateController.resetLessonState();
        _lessonController.clearPerformance();
      }
    } catch (e) {
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      // On error during refresh, keep old concepts if we had them
      if (!isRefresh || _stateController.concepts.isEmpty) {
        _stateController.clearConceptsAndExercises();
      }
      _stateController.setErrorMessage('Error loading new cards: ${e.toString()}');
    }
  }
  
  Future<void> refresh({
    int? cardsToLearn,
    String? cardMode,
  }) async {
    _updateUserDependentState();
    if (_authProvider.currentUser != null && _authProvider.currentUser!.langLearning != null && _authProvider.currentUser!.langLearning!.isNotEmpty) {
      _stateController.setLearningLanguage(_authProvider.currentUser!.langLearning);
    }
    // Use generateWorkout to refresh with provided settings or current settings (same as Generate Lesson button)
    await generateWorkout(
      cardsToLearn: cardsToLearn ?? _stateController.cardsToLearn,
      cardMode: cardMode ?? _stateController.cardMode,
    );
  }
  
  Future<void> generateWorkout({
    required int cardsToLearn,
    required String cardMode,
  }) async {
    _stateController.setCardsToLearn(cardsToLearn);
    // For 'auto' mode, we'll determine the actual mode in loadNewCards
    // For explicit modes, set it here
    if (cardMode != 'auto') {
      _stateController.setCardMode(cardMode);
    }
    await loadNewCards(
      isRefresh: true, // Use refresh mode to avoid showing big spinner
      cardMode: cardMode,
    );
  }
}
