import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:volume_controller/volume_controller.dart';

/// Main learn controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing LearnScreen.
class LearnController extends ChangeNotifier implements FilterState {
  final AuthProvider _authProvider;
  final LessonCompletionNotifier _lessonCompletionNotifier;
  final LearnStateController _stateController;
  final LearnFilterController _filterController;
  final LearnLessonController _lessonController;
  String _searchQuery = '';
  Timer? _searchDebounceTimer;

  int? _previousUserId;
  int? _initializedUserId;
  Future<void>? _initializeInFlight;
  String? _workoutCacheScopeKey;
  final Map<String, _CachedWorkout> _workoutCache = <String, _CachedWorkout>{};
  final Map<String, Future<void>> _prefetchInFlight = <String, Future<void>>{};
  final Set<String> _staleWorkoutKeys = <String>{};

  static const Set<String> _audioExerciseApiTypes = {
    'match_audio_image',
    'match_image_audio',
  };

  LearnController(
    this._authProvider, {
    required LessonCompletionNotifier lessonCompletionNotifier,
  })  : _lessonCompletionNotifier = lessonCompletionNotifier,
        _stateController = LearnStateController(),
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
    final learningBefore = _stateController.learningLanguage;

    _updateUserDependentState();

    final learningAfter = _stateController.learningLanguage;

    // Same user switched learning language (app bar / profile): drop cached workout so
    // [generateWorkout] cannot skip reload while old-language exercises are still loaded.
    if (previousUserId != null &&
        currentUserId != null &&
        previousUserId == currentUserId &&
        learningBefore != learningAfter) {
      _clearWorkoutCache();
      _stateController.clearConceptsAndExercises();
      _stateController.resetLessonState();
      _stateController.setCounts(
        totalConceptsCount: 0,
        filteredConceptsCount: 0,
        conceptsWithBothLanguagesCount: 0,
        conceptsWithoutCardsCount: 0,
        dueCardsCount: 0,
      );
      _lessonController.clearPerformance();
    }

    if (previousUserId == null && currentUserId != null) {
      _clearWorkoutCache();
      resetFiltersToDefault();
    }
    if (previousUserId != null &&
        currentUserId != null &&
        previousUserId != currentUserId) {
      _clearWorkoutCache();
    }
    if (previousUserId != null && currentUserId == null) {
      _clearWorkoutCache();
    }

    _previousUserId = currentUserId;
    notifyListeners();
  }

  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null &&
        user.langLearning != null &&
        user.langLearning!.isNotEmpty) {
      _stateController.setLearningLanguage(user.langLearning);
      _stateController.setNativeLanguage(user.langNative);
    } else {
      _stateController.setLearningLanguage(null);
      _stateController.setNativeLanguage(null);
    }
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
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
  int get conceptsWithBothLanguagesCount =>
      _stateController.conceptsWithBothLanguagesCount;
  int get conceptsWithoutCardsCount =>
      _stateController.conceptsWithoutCardsCount;
  int get dueCardsCount => _stateController.dueCardsCount;
  String get searchQuery => _searchQuery;

  // Lesson state getters
  bool get isLessonActive => _stateController.isLessonActive;
  int get currentLessonIndex => _stateController.currentLessonIndex;
  int get cardsToLearn => _stateController.cardsToLearn;
  bool get showReportCard => _stateController.showReportCard;
  String get cardMode => _stateController.cardMode;
  bool get includeNewCards => _stateController.includeNewCards;
  bool get includeLearnedCards => _stateController.includeLearnedCards;
  LessonScenario get activeLessonScenario =>
      _stateController.activeLessonScenario;
  String get activeLessonScenarioLabel =>
      LessonScenarioRegistry.configFor(_stateController.activeLessonScenario)
          .displayName;

  // Performance tracking getters
  List<ExercisePerformance> get exercisePerformances =>
      _lessonController.exercisePerformances;

  // FilterState interface implementation - delegate to filter controller
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLearningStatus =>
      _filterController.selectedLearningStatus;
  // Used for API params (getEffective*), not in filter sheet UI
  bool get hasImages => _filterController.hasImages;
  bool get hasNoImages => _filterController.hasNoImages;
  bool get hasAudio => _filterController.hasAudio;
  bool get hasNoAudio => _filterController.hasNoAudio;
  bool get isComplete => _filterController.isComplete;
  bool get isIncomplete => _filterController.isIncomplete;
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  Set<String> get selectedLearningScriptCodes =>
      _filterController.selectedLearningScriptCodes;

  // ============================================================================
  // Setters - delegate to sub-controllers
  // ============================================================================

  void setCardsToLearn(int count) => _stateController.setCardsToLearn(count);
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;

    _searchQuery = query;
    _clearWorkoutCache();
    _searchDebounceTimer?.cancel();

    if (query.trim().isEmpty) {
      unawaited(refresh());
    } else {
      _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () {
        unawaited(refresh());
      });
    }

    notifyListeners();
  }

  void batchUpdateFilters({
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
    Set<String>? learningScriptCodes,
  }) =>
      () {
        _filterController.batchUpdateFilters(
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
          learningScriptCodes: learningScriptCodes,
        );
        _clearWorkoutCache();
      }();

  void resetFiltersToDefault() {
    _filterController.resetFiltersToDefault();
    _clearWorkoutCache();
  }

  // ============================================================================
  // Effective filter methods - delegate to filter controller
  // ============================================================================

  List<int>? getEffectiveTopicIds() => _filterController.getEffectiveTopicIds();
  String? getEffectiveLeitnerBinsForUser() =>
      _filterController.getEffectiveLeitnerBinsForUser();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() =>
      _filterController.getEffectiveLearningStatus();
  List<String>? getEffectiveLearningScriptCodes() =>
      _filterController.getEffectiveLearningScriptCodes();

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
    if (_stateController.currentLessonIndex <
        _stateController.exercises.length - 1) {
      unawaited(LemmaAudioService.stop());
      _stateController
          .setCurrentLessonIndex(_stateController.currentLessonIndex + 1);
    }
  }

  void previousCard() {
    if (_stateController.currentLessonIndex > 0) {
      unawaited(LemmaAudioService.stop());
      _stateController
          .setCurrentLessonIndex(_stateController.currentLessonIndex - 1);
    }
  }

  Future<void> finishLesson() async {
    unawaited(LemmaAudioService.stop());
    // Show report card immediately (offline-first approach)
    _stateController.setShowReportCard(true);
    _stateController.setLessonActive(false);
    _stateController.setCurrentLessonIndex(0);

    // Start DB sync in background (don't await - let it run while report card is shown)
    // Sync to backend if user is logged in and we have exercises
    if (_authProvider.currentUser != null &&
        _lessonController.exercisePerformances.isNotEmpty) {
      final future = _syncLessonToBackend();
      _lessonController.setDbUpdateFuture(future);
    }
  }

  Future<void> _syncLessonToBackend() async {
    try {
      // Determine lesson kind from current mode.
      final kind = _stateController.cardMode;

      final result = await LessonService.completeLesson(
        userId: _authProvider.currentUser!.id,
        kind: kind,
        performances: _lessonController.exercisePerformances,
      );

      if (result['success'] == true) {
        // Success - lesson synced to backend
        // Notify that lesson is completed so calendar can refresh
        _lessonCompletionNotifier.notifyLessonCompleted();
      }
    } catch (e) {
      // Network or other error - log but don't block user
      // Error syncing lesson, but user can continue
    }
  }

  Future<void> dismissLesson({bool saveProgress = false}) async {
    unawaited(LemmaAudioService.stop());
    if (saveProgress &&
        _authProvider.currentUser != null &&
        _lessonController.exercisePerformances.isNotEmpty) {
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

  void startExerciseTracking(Exercise exercise) =>
      _lessonController.startExerciseTracking(exercise);

  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) =>
      _lessonController.completeExerciseTracking(
        exercise,
        outcome,
        hintCount: hintCount,
        failureReason: failureReason,
      );

  /// Backfill generated lemma audio URL across all in-memory lesson exercises.
  ///
  /// This lets discovery prefetch update subsequent exercises immediately.
  void backfillLemmaAudioInLesson({
    required int lemmaId,
    required String audioPath,
  }) {
    if (audioPath.trim().isEmpty) return;
    final normalizedAudioPath = audioPath.trim();
    var anyChanged = false;

    Map<String, dynamic> updateLearningLemmaAudio(
        Map<String, dynamic> container) {
      final learningLemma = container['learning_lemma'];
      if (learningLemma is! Map<String, dynamic>) {
        return container;
      }
      final currentLemmaId = learningLemma['id'] as int?;
      if (currentLemmaId != lemmaId) {
        return container;
      }
      final existingPath = (learningLemma['audio_path'] as String?)?.trim();
      if (existingPath == normalizedAudioPath) {
        return container;
      }
      anyChanged = true;
      return {
        ...container,
        'learning_lemma': {
          ...learningLemma,
          'audio_path': normalizedAudioPath,
        },
      };
    }

    final updatedExercises = _stateController.exercises.map((exercise) {
      final updatedConcept = updateLearningLemmaAudio(exercise.concept);
      Map<String, dynamic>? updatedExerciseData = exercise.exerciseData;

      final allConcepts = exercise.exerciseData?['all_concepts'];
      if (allConcepts is List) {
        var allConceptsChanged = false;
        final updatedAllConcepts = allConcepts.map((rawConcept) {
          if (rawConcept is! Map<String, dynamic>) {
            return rawConcept;
          }
          final updatedConceptMap = updateLearningLemmaAudio(rawConcept);
          if (!identical(updatedConceptMap, rawConcept)) {
            allConceptsChanged = true;
          }
          return updatedConceptMap;
        }).toList();
        if (allConceptsChanged) {
          updatedExerciseData = {
            ...(exercise.exerciseData ?? <String, dynamic>{}),
            'all_concepts': updatedAllConcepts,
          };
        }
      }

      if (!identical(updatedConcept, exercise.concept) ||
          !identical(updatedExerciseData, exercise.exerciseData)) {
        return exercise.copyWith(
          concept: updatedConcept,
          exerciseData: updatedExerciseData,
        );
      }
      return exercise;
    }).toList();

    if (anyChanged) {
      _stateController.setExercises(updatedExercises);
    }
  }

  String _sortedCsv<T extends Comparable<dynamic>>(Iterable<T> values) {
    final sorted = values.toList()..sort();
    return sorted.join(',');
  }

  String _workoutScopeKey() {
    final user = _authProvider.currentUser;
    final userId = user?.id.toString() ?? 'none';
    final learningLanguage = _stateController.learningLanguage ?? '';
    final nativeLanguage = _stateController.nativeLanguage ?? '';
    final topicIds = _filterController.getEffectiveTopicIds() ?? const <int>[];
    final learningScripts =
        _filterController.getEffectiveLearningScriptCodes() ?? const <String>[];
    return [
      userId,
      learningLanguage,
      nativeLanguage,
      _searchQuery.trim(),
      _sortedCsv(topicIds),
      _filterController.showLemmasWithoutTopic ? '1' : '0',
      getEffectiveHasImages()?.toString() ?? '',
      getEffectiveHasAudio()?.toString() ?? '',
      getEffectiveIsComplete()?.toString() ?? '',
      getEffectiveLeitnerBinsForUser() ?? '',
      getEffectiveLearningStatus() ?? '',
      _sortedCsv(learningScripts),
    ].join('|');
  }

  void _clearWorkoutCache() {
    _workoutCache.clear();
    _prefetchInFlight.clear();
    _staleWorkoutKeys.clear();
    _workoutCacheScopeKey = null;
  }

  void _syncWorkoutCacheScope() {
    final nextScope = _workoutScopeKey();
    if (_workoutCacheScopeKey == nextScope) return;
    _workoutCache.clear();
    _prefetchInFlight.clear();
    _staleWorkoutKeys.clear();
    _workoutCacheScopeKey = nextScope;
  }

  String _workoutCacheKey({
    required String cardMode,
    required int cardsToLearn,
  }) {
    return '$cardMode|$cardsToLearn';
  }

  void _putWorkoutCache({
    required String cardMode,
    required int cardsToLearn,
    required _LoadedWorkout payload,
  }) {
    final cacheKey = _workoutCacheKey(
      cardMode: cardMode,
      cardsToLearn: cardsToLearn,
    );
    _workoutCache[cacheKey] = _CachedWorkout(
      payload: payload,
      storedAt: DateTime.now(),
    );
    _staleWorkoutKeys.remove(cacheKey);
  }

  _LoadedWorkout? _getWorkoutCache({
    required String cardMode,
    required int cardsToLearn,
  }) {
    final key =
        _workoutCacheKey(cardMode: cardMode, cardsToLearn: cardsToLearn);
    if (_staleWorkoutKeys.contains(key)) return null;
    return _workoutCache[key]?.payload;
  }

  void invalidateWorkoutsForModes(Iterable<String> cardModes) {
    _syncWorkoutCacheScope();
    for (final mode in cardModes) {
      final cardsToLearn = _cardsToLearnForMode(mode);
      final key = _workoutCacheKey(cardMode: mode, cardsToLearn: cardsToLearn);
      _workoutCache.remove(key);
      _staleWorkoutKeys.add(key);
    }
  }

  void _applyWorkoutToState({
    required _LoadedWorkout payload,
    required String cardMode,
    required int cardsToLearn,
  }) {
    _stateController.setCardMode(cardMode);
    _stateController.setCardsToLearn(cardsToLearn);
    _stateController.setConcepts(payload.concepts);
    _stateController.setExercises(payload.exercises);
    _stateController.setNativeLanguage(payload.nativeLanguage);
    _stateController.setCounts(
      totalConceptsCount: payload.totalConceptsCount,
      filteredConceptsCount: payload.filteredConceptsCount,
      conceptsWithBothLanguagesCount: payload.conceptsWithBothLanguagesCount,
      conceptsWithoutCardsCount: payload.conceptsWithoutCardsCount,
      dueCardsCount: payload.dueCardsCount,
    );
    _stateController.setActiveLessonScenario(
      _resolveScenarioFromLoadedResult(cardMode: cardMode),
    );
    _stateController.setErrorMessage(null);
    _stateController.resetLessonState();
    _lessonController.clearPerformance();
  }

  // ============================================================================
  // Card loading and workout generation
  // ============================================================================

  Future<void> initialize() async {
    final userId = _authProvider.currentUser?.id;
    if (_initializeInFlight != null) {
      await _initializeInFlight;
      return;
    }
    if (userId != null &&
        _initializedUserId == userId &&
        (_stateController.concepts.isNotEmpty ||
            _stateController.totalConceptsCount > 0)) {
      return;
    }
    final completer = Completer<void>();
    _initializeInFlight = completer.future;
    try {
      _updateUserDependentState();
      // Use learningLanguage which is set by _updateUserDependentState()
      // This ensures we're using the correct value even if user data loads asynchronously
      if (_authProvider.currentUser != null &&
          _stateController.learningLanguage != null &&
          _stateController.learningLanguage!.isNotEmpty) {
        await loadNewCards(cardMode: 'learned', useCache: true);
        _initializedUserId = userId;
      } else {
        _stateController.setLoading(false);
        // Only set error message if user is logged in but missing language
        // When logged out, allow UI to render with empty state
        if (_authProvider.currentUser != null) {
          _stateController.setErrorMessage(
              'Please set your learning language in Profile settings');
        } else {
          _stateController.setErrorMessage(null);
        }
      }
    } finally {
      completer.complete();
      _initializeInFlight = null;
    }
  }

  Future<void> refreshUser() async {
    _updateUserDependentState();
    // If we now have a learning language but were showing an error, try to load cards
    if (_authProvider.currentUser != null &&
        _stateController.learningLanguage != null &&
        _stateController.learningLanguage!.isNotEmpty) {
      if (_stateController.errorMessage ==
          'Please set your learning language in Profile settings') {
        _stateController.setErrorMessage(null);
        _stateController.setLoading(true);
        await loadNewCards(cardMode: 'learned');
      }
    }
  }

  Future<void> prefetchWorkoutsForModes({
    required Iterable<String> cardModes,
    int? cardsToLearn,
    bool forceRefresh = false,
  }) async {
    _syncWorkoutCacheScope();
    final user = _authProvider.currentUser;
    final learningLanguage = _stateController.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return;
    }

    final futures = <Future<void>>[];
    for (final mode in cardModes) {
      final effectiveCardsToLearn = cardsToLearn ?? _cardsToLearnForMode(mode);
      final cacheKey =
          _workoutCacheKey(cardMode: mode, cardsToLearn: effectiveCardsToLearn);
      if (forceRefresh) {
        _workoutCache.remove(cacheKey);
        _staleWorkoutKeys.add(cacheKey);
      } else if (_workoutCache.containsKey(cacheKey)) {
        continue;
      }
      final existing = _prefetchInFlight[cacheKey];
      if (existing != null) {
        futures.add(existing);
        continue;
      }
      final task = () async {
        try {
          final loaded = await _fetchWorkout(
            requestedMode: mode,
            cardsToLearn: effectiveCardsToLearn,
          );
          if (loaded != null) {
            _putWorkoutCache(
              cardMode: mode,
              cardsToLearn: effectiveCardsToLearn,
              payload: loaded,
            );
          }
        } finally {
          _prefetchInFlight.remove(cacheKey);
        }
      }();
      _prefetchInFlight[cacheKey] = task;
      futures.add(task);
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  int _cardsToLearnForMode(String cardMode) {
    switch (cardMode) {
      case 'new':
        return LessonScenarioRegistry.newCards.cardsToLearn;
      case 'practice':
        return LessonScenarioRegistry.practiceCards.cardsToLearn;
      case 'learned':
      default:
        return LessonScenarioRegistry.reviewCards.cardsToLearn;
    }
  }

  Future<_LoadedWorkout?> _fetchWorkout({
    required String requestedMode,
    required int cardsToLearn,
  }) async {
    final user = _authProvider.currentUser;
    final learningLanguage = _stateController.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return null;
    }

    final includeNewCards = requestedMode == 'new';
    final includeLearnedCards =
        requestedMode == 'learned' || requestedMode == 'practice';
    final maxN = includeNewCards ? 4 : cardsToLearn;

    final result = await LearnService.getNewCards(
      userId: user.id,
      language: learningLanguage,
      nativeLanguage: user.langNative,
      maxN: maxN,
      search: _searchQuery.trim().isNotEmpty ? _searchQuery.trim() : null,
      topicIds: getEffectiveTopicIds(),
      includeWithoutTopic: _filterController.showLemmasWithoutTopic,
      hasImages: getEffectiveHasImages(),
      hasAudio: getEffectiveHasAudio(),
      isComplete: getEffectiveIsComplete(),
      includeWithUserLemma: includeLearnedCards,
      includeWithoutUserLemma: includeNewCards,
      leitnerBins: getEffectiveLeitnerBinsForUser(),
      learningStatus: getEffectiveLearningStatus(),
      learningScriptCodes: _filterController.getEffectiveLearningScriptCodes(),
      cardMode: requestedMode,
    );
    if (result['success'] != true) return null;

    final conceptsList = result['concepts'] as List<dynamic>?;
    final concepts = conceptsList
            ?.map((concept) => concept as Map<String, dynamic>)
            .toList() ??
        [];

    final dueConceptIds = result['due_concept_ids'] as List<dynamic>?;
    final dueConceptIdsList = dueConceptIds?.map((id) => id as int).toList();
    final hasAudibleVolume = await _hasAudibleDeviceVolume();

    List<Exercise> exercises = const <Exercise>[];
    if (concepts.isNotEmpty) {
      final exercisesResult = await LearnService.generateExercises(
        concepts: concepts,
        cardMode: requestedMode == 'practice' ? 'learned' : requestedMode,
        dueConceptIds: dueConceptIdsList,
        lessonFlow: requestedMode == 'practice' ? 'practice_swipe' : null,
      );
      if (exercisesResult['success'] != true) return null;
      final exercisesList = exercisesResult['exercises'] as List<dynamic>?;
      final filteredExercisesList = _filterAudioExercisesByVolume(
        exercisesList: exercisesList,
        hasAudibleVolume: hasAudibleVolume,
      );
      exercises = filteredExercisesList?.map((exercise) {
            final exerciseMap = exercise;
            return Exercise(
              id: exerciseMap['id'] as String,
              type: ExerciseType.values.firstWhere(
                (e) => e.apiValue == exerciseMap['type'] as String,
                orElse: () => ExerciseType.discovery,
              ),
              concept: exerciseMap['concept'] as Map<String, dynamic>,
              exerciseData:
                  exerciseMap['exerciseData'] as Map<String, dynamic>?,
            );
          }).toList() ??
          const <Exercise>[];
    }

    return _LoadedWorkout(
      concepts: concepts,
      exercises: exercises,
      nativeLanguage: result['native_language'] as String?,
      totalConceptsCount: result['total_concepts_count'] as int? ?? 0,
      filteredConceptsCount: result['filtered_concepts_count'] as int? ?? 0,
      conceptsWithBothLanguagesCount:
          result['concepts_with_both_languages_count'] as int? ?? 0,
      conceptsWithoutCardsCount:
          result['concepts_without_cards_count'] as int? ?? 0,
      dueCardsCount: result['due_cards_count'] as int? ?? 0,
    );
  }

  Future<void> loadNewCards({
    bool isRefresh = false,
    String? cardMode,
    bool useCache = false,
  }) async {
    final requestedMode =
        (cardMode == null || cardMode.isEmpty) ? 'learned' : cardMode;
    final cardsToLearn = _stateController.cardsToLearn;
    _syncWorkoutCacheScope();

    if (_authProvider.currentUser == null ||
        _stateController.learningLanguage == null) {
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      _stateController.setErrorMessage(
          'Please set your learning language in Profile settings');
      return;
    }

    if (isRefresh) {
      _stateController.setRefreshing(true);
      _stateController
          .setLoading(false); // Ensure isLoading is false when refreshing
    } else {
      _stateController.setLoading(true);
      _stateController
          .setRefreshing(false); // Ensure isRefreshing is false when loading
    }
    _stateController.setErrorMessage(null);

    try {
      final cached = useCache
          ? _getWorkoutCache(
              cardMode: requestedMode,
              cardsToLearn: cardsToLearn,
            )
          : null;
      _stateController.setCardMode(requestedMode);
      _stateController.setCardsToLearn(cardsToLearn);
      if (cached != null) {
        _stateController.setLoading(false);
        _stateController.setRefreshing(false);
        _applyWorkoutToState(
          payload: cached,
          cardMode: requestedMode,
          cardsToLearn: cardsToLearn,
        );
        return;
      }

      final loaded = await _fetchWorkout(
        requestedMode: requestedMode,
        cardsToLearn: cardsToLearn,
      );
      if (loaded != null) {
        _stateController.setLoading(false);
        _stateController.setRefreshing(false);
        _putWorkoutCache(
          cardMode: requestedMode,
          cardsToLearn: cardsToLearn,
          payload: loaded,
        );
        _applyWorkoutToState(
          payload: loaded,
          cardMode: requestedMode,
          cardsToLearn: cardsToLearn,
        );
      } else {
        _stateController.setLoading(false);
        _stateController.setRefreshing(false);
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
        _stateController.setErrorMessage('Failed to load new cards');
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
      _stateController
          .setErrorMessage('Error loading new cards: ${e.toString()}');
    }
  }

  Future<void> refresh({
    int? cardsToLearn,
    String? cardMode,
  }) async {
    _updateUserDependentState();
    if (_authProvider.currentUser != null &&
        _authProvider.currentUser!.langLearning != null &&
        _authProvider.currentUser!.langLearning!.isNotEmpty) {
      _stateController
          .setLearningLanguage(_authProvider.currentUser!.langLearning);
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
    bool preferCached = false,
  }) async {
    // Always call through to [loadNewCards]: skipping when exercises were already loaded
    // breaks pull-to-refresh and post-lesson hub refresh — SRS/due counts update on the server
    // but the in-memory workout stays stale (same cards, wrong due counter).

    final requestedScenario = _resolveScenarioFromRequestedMode(cardMode);
    _stateController.setActiveLessonScenario(requestedScenario);
    _stateController.setCardsToLearn(cardsToLearn);
    _stateController.setCardMode(cardMode);
    _syncWorkoutCacheScope();
    if (preferCached) {
      final cacheKey =
          _workoutCacheKey(cardMode: cardMode, cardsToLearn: cardsToLearn);
      final inFlight = _prefetchInFlight[cacheKey];
      if (inFlight != null) {
        await inFlight;
      }
      final cached =
          _getWorkoutCache(cardMode: cardMode, cardsToLearn: cardsToLearn);
      if (cached != null) {
        _applyWorkoutToState(
          payload: cached,
          cardMode: cardMode,
          cardsToLearn: cardsToLearn,
        );
        return;
      }
    }
    await loadNewCards(
      isRefresh: true, // Use refresh mode to avoid showing big spinner
      cardMode: cardMode,
      useCache: false,
    );
  }

  bool canStartLessonFromCurrentWorkout({
    required int cardsToLearn,
    required String cardMode,
  }) {
    _syncWorkoutCacheScope();
    final cacheKey =
        _workoutCacheKey(cardMode: cardMode, cardsToLearn: cardsToLearn);
    if (_staleWorkoutKeys.contains(cacheKey)) return false;
    if (_prefetchInFlight.containsKey(cacheKey)) return false;
    if (_stateController.exercises.isEmpty) return false;
    if (_stateController.cardsToLearn != cardsToLearn) return false;
    final requestedScenario = _resolveScenarioFromRequestedMode(cardMode);
    if (_stateController.activeLessonScenario != requestedScenario) {
      return false;
    }

    if (_stateController.cardMode != cardMode) {
      return false;
    }
    return true;
  }

  LessonScenario _resolveScenarioFromRequestedMode(String cardMode) {
    if (cardMode == 'new') {
      return LessonScenario.newCards;
    }
    if (cardMode == 'practice') {
      return LessonScenario.practiceCards;
    }
    return LessonScenario.reviewCards;
  }

  LessonScenario _resolveScenarioFromLoadedResult({
    required String cardMode,
  }) {
    if (cardMode == 'new') {
      return LessonScenario.newCards;
    }
    if (cardMode == 'practice') {
      return LessonScenario.practiceCards;
    }
    return LessonScenario.reviewCards;
  }

  /// Generates a lesson for exactly one concept from concept drawer.
  Future<bool> generateSingleConceptLesson({
    required int conceptId,
  }) async {
    if (_authProvider.currentUser == null ||
        _stateController.learningLanguage == null) {
      _stateController.setErrorMessage(
          'Please set your learning language in Profile settings');
      return false;
    }

    _stateController.setRefreshing(true);
    _stateController.setLoading(false);
    _stateController.setErrorMessage(null);

    try {
      final result = await LearnService.getNewCards(
        userId: _authProvider.currentUser!.id,
        language: _stateController.learningLanguage!,
        nativeLanguage: _authProvider.currentUser!.langNative,
        maxN: 1,
        includeWithUserLemma: false,
        includeWithoutUserLemma: true,
        cardMode: 'new',
        conceptId: conceptId,
        learningScriptCodes:
            _filterController.getEffectiveLearningScriptCodes(),
      );

      _stateController.setRefreshing(false);
      _stateController.setLoading(false);

      if (result['success'] != true) {
        _stateController.setErrorMessage(
            result['message'] as String? ?? 'Failed to load concept lesson');
        return false;
      }

      final conceptsList = result['concepts'] as List<dynamic>?;
      final concepts = conceptsList
              ?.map((concept) => concept as Map<String, dynamic>)
              .toList() ??
          [];
      if (concepts.isEmpty) {
        _stateController
            .setErrorMessage('Could not start lesson for this concept');
        _stateController.setExercises([]);
        return false;
      }

      _stateController.setConcepts(concepts);
      _stateController.setCardMode('new');
      _stateController.setNativeLanguage(result['native_language'] as String?);
      _stateController.setCounts(
        totalConceptsCount: result['total_concepts_count'] as int? ?? 0,
        filteredConceptsCount: result['filtered_concepts_count'] as int? ?? 0,
        conceptsWithBothLanguagesCount:
            result['concepts_with_both_languages_count'] as int? ?? 0,
        conceptsWithoutCardsCount:
            result['concepts_without_cards_count'] as int? ?? 0,
        dueCardsCount: result['due_cards_count'] as int? ?? 0,
      );

      final exercisesResult = await LearnService.generateExercises(
        concepts: concepts,
        cardMode: 'new',
        lessonFlow: 'drawer_single',
      );

      if (exercisesResult['success'] != true) {
        _stateController.setExercises([]);
        _stateController.setErrorMessage(
            exercisesResult['message'] as String? ??
                'Failed to generate exercises');
        return false;
      }

      final exercisesList = exercisesResult['exercises'] as List<dynamic>?;
      final hasAudibleVolume = await _hasAudibleDeviceVolume();
      final filteredExercisesList = _filterAudioExercisesByVolume(
        exercisesList: exercisesList,
        hasAudibleVolume: hasAudibleVolume,
      );
      final exercises = filteredExercisesList?.map((exercise) {
            final exerciseMap = exercise;
            return Exercise(
              id: exerciseMap['id'] as String,
              type: ExerciseType.values.firstWhere(
                (e) => e.apiValue == exerciseMap['type'] as String,
                orElse: () => ExerciseType.discovery,
              ),
              concept: exerciseMap['concept'] as Map<String, dynamic>,
              exerciseData:
                  exerciseMap['exerciseData'] as Map<String, dynamic>?,
            );
          }).toList() ??
          [];

      _stateController.setExercises(exercises);
      _stateController.resetLessonState();
      _lessonController.clearPerformance();
      _stateController.setErrorMessage(null);
      return exercises.isNotEmpty;
    } catch (e) {
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      _stateController.setExercises([]);
      _stateController
          .setErrorMessage('Error loading concept lesson: ${e.toString()}');
      return false;
    }
  }

  Future<bool> _hasAudibleDeviceVolume() async {
    try {
      final volume = await VolumeController.instance.getVolume();
      return volume > 0;
    } catch (_) {
      // If platform volume check fails, keep current behavior.
      return true;
    }
  }

  List<Map<String, dynamic>>? _filterAudioExercisesByVolume({
    required List<dynamic>? exercisesList,
    required bool hasAudibleVolume,
  }) {
    if (exercisesList == null) {
      return null;
    }

    final typedExercises = exercisesList
        .whereType<Map<String, dynamic>>()
        .map((exercise) => Map<String, dynamic>.from(exercise))
        .toList();

    if (hasAudibleVolume) {
      return typedExercises;
    }

    return typedExercises.where((exercise) {
      final type = exercise['type'] as String?;
      return type == null || !_audioExerciseApiTypes.contains(type);
    }).toList();
  }
}

class _LoadedWorkout {
  final List<Map<String, dynamic>> concepts;
  final List<Exercise> exercises;
  final String? nativeLanguage;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;

  const _LoadedWorkout({
    required this.concepts,
    required this.exercises,
    required this.nativeLanguage,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
  });
}

class _CachedWorkout {
  final _LoadedWorkout payload;
  final DateTime storedAt;

  const _CachedWorkout({
    required this.payload,
    required this.storedAt,
  });
}
