import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart';

part 'learn_controller_filters.dart';
part 'learn_controller_workout_cache.dart';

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
  int? _accessibleCardCount;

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
    final nativeBefore = _stateController.nativeLanguage;

    _updateUserDependentState();

    final learningAfter = _stateController.learningLanguage;
    final nativeAfter = _stateController.nativeLanguage;

    final userIdChanged = previousUserId != currentUserId;
    final languageOnlyChange = !userIdChanged &&
        currentUserId != null &&
        (learningBefore != learningAfter || nativeBefore != nativeAfter);

    // Same user switched learning language: drop workout *cache* only.
    // Leave displayed concepts/counts until LearnScreen arms its UI freeze so
    // the hub never paints an empty cleared state mid-switch.
    if (languageOnlyChange) {
      _clearWorkoutCache();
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
      _accessibleCardCount = null;
    }

    _previousUserId = currentUserId;
    // Same-user language changes: LearnScreen freezes then clears display;
    // skip notify so we do not rebuild with a half-updated hub mid-switch.
    if (!languageOnlyChange) {
      notifyListeners();
    }
  }

  /// Clears hub workout/lesson display after Learn UI freeze is armed.
  void clearDisplayedStateForLanguageSwitch() {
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

  /// Unfiltered catalog size (owned + subscribed + shared). Independent of Learn filters.
  int? get accessibleCardCount => _accessibleCardCount;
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

  // FilterState interface implementation — only the four interface members
  // live here; everything else is in `_LearnControllerFilters`.
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLearningStatus =>
      _filterController.selectedLearningStatus;
  @override
  Set<String> get selectedCardKinds => _filterController.selectedCardKinds;
  @override
  Set<String> get selectedWordTypes => _filterController.selectedWordTypes;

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

  // ============================================================================
  // Lesson management methods
  // ============================================================================

  /// Returns true when a lesson actually started. Empty workouts are a no-op
  /// so the Learn hub can clear any start-snapshot freeze and retry a fetch.
  bool startLesson() {
    if (_stateController.exercises.isEmpty) {
      return false;
    }
    _stateController.setLessonActive(true);
    _stateController.setCurrentLessonIndex(0);
    _stateController.setShowReportCard(false);
    _lessonController.clearPerformance();
    LearnControllerAudioHelper.prefetchLessonAudioFrom(
      exercises: _stateController.exercises,
      fromIndex: 0,
      onBackfill: backfillLemmaAudioInLesson,
    );
    return true;
  }

  void nextCard() {
    if (_stateController.currentLessonIndex <
        _stateController.exercises.length - 1) {
      unawaited(LemmaAudioService.stop());
      _stateController
          .setCurrentLessonIndex(_stateController.currentLessonIndex + 1);
      LearnControllerAudioHelper.prefetchLessonAudioFrom(
        exercises: _stateController.exercises,
        fromIndex: _stateController.currentLessonIndex,
        onBackfill: backfillLemmaAudioInLesson,
      );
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

    // Start DB sync in background (don't await). The report can be dismissed
    // immediately; hub refresh waits for this future afterwards.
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
    // Keep the in-flight lesson sync so hub refresh can still await it.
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

  /// Backfill a generated/uploaded concept image across all in-memory lesson exercises.
  ///
  /// Discovery updates the card locally first; later image exercises read
  /// [Exercise.concept]['image_url'] from this shared lesson payload.
  void backfillConceptImageInLesson({
    required int conceptId,
    required String imageUrl,
  }) {
    final normalizedImageUrl = imageUrl.trim();
    if (normalizedImageUrl.isEmpty) return;
    var anyChanged = false;

    Map<String, dynamic> updateConceptImage(Map<String, dynamic> container) {
      if (conceptIdAsIntFromJson(container) != conceptId) {
        return container;
      }
      final existing = (container['image_url'] as String?)?.trim();
      if (existing == normalizedImageUrl) {
        return container;
      }
      anyChanged = true;
      return {
        ...container,
        'image_url': normalizedImageUrl,
      };
    }

    final updatedExercises = _stateController.exercises.map((exercise) {
      final updatedConcept = updateConceptImage(exercise.concept);
      Map<String, dynamic>? updatedExerciseData = exercise.exerciseData;

      final allConcepts = exercise.exerciseData?['all_concepts'];
      if (allConcepts is List) {
        var allConceptsChanged = false;
        final updatedAllConcepts = allConcepts.map((rawConcept) {
          if (rawConcept is! Map<String, dynamic>) {
            return rawConcept;
          }
          final updatedConceptMap = updateConceptImage(rawConcept);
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

  // ============================================================================
  // Card loading and workout generation
  // ============================================================================
  //
  // Most workout fetch/cache logic lives in `_LearnControllerWorkoutCache`;
  // only `initialize`, `refreshUser`, and the user-facing entry points stay
  // here so the controller body still reads top-down.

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
        _stateController.setLoading(false);
        _stateController.setRefreshing(false);
        _stateController.setErrorMessage(null);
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
    if (_authProvider.currentUser != null) {
      unawaited(loadAccessibleCardCount());
    }
  }

  /// Total cards the user can open in My cards: created, subscribed, or shared.
  /// Not affected by Learn/dictionary filters.
  Future<void> loadAccessibleCardCount() async {
    final user = _authProvider.currentUser;
    if (user == null) {
      if (_accessibleCardCount != null) {
        _accessibleCardCount = null;
        notifyListeners();
      }
      return;
    }
    try {
      final count = await DictionaryService.instance.getConceptCountTotal(
        userId: user.id,
      );
      if (_accessibleCardCount == count) return;
      _accessibleCardCount = count;
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint(
        'Error loading accessible card count: $error\n$stackTrace',
      );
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
      final hasAudibleVolume =
          await LearnControllerAudioHelper.hasAudibleDeviceVolume();
      final filteredExercisesList =
          LearnControllerAudioHelper.filterAudioExercisesByVolume(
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
      LearnControllerAudioHelper.prefetchLessonAudioFrom(
        exercises: _stateController.exercises,
        fromIndex: 0,
        onBackfill: backfillLemmaAudioInLesson,
      );
      if (exercises.isNotEmpty) {
        // Active before this method returns, so a hub refresh queued in the
        // gap before the caller reaches startLesson() cannot drop the cards.
        _stateController.setLessonActive(true);
        _stateController.setCurrentLessonIndex(0);
      }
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

  @visibleForTesting
  void debugSeedDisplayedWorkoutForTest({
    required List<Exercise> exercises,
    String cardMode = 'learned',
    int cardsToLearn = 10,
  }) {
    _stateController.setExercises(exercises);
    _stateController.setConcepts(
      exercises.map((e) => e.concept).toList(),
    );
    _stateController.setCardMode(cardMode);
    _stateController.setCardsToLearn(cardsToLearn);
    _stateController.setActiveLessonScenario(
      cardMode == 'new'
          ? LessonScenario.newCards
          : cardMode == 'practice'
              ? LessonScenario.practiceCards
              : LessonScenario.reviewCards,
    );
  }

  @visibleForTesting
  void debugSeedWorkoutCacheForTest({
    required String cardMode,
    required int cardsToLearn,
    required List<Exercise> exercises,
  }) {
    _syncWorkoutCacheScope();
    _putWorkoutCache(
      cardMode: cardMode,
      cardsToLearn: cardsToLearn,
      payload: _LoadedWorkout(
        concepts: exercises.map((e) => e.concept).toList(),
        exercises: exercises,
        nativeLanguage: 'en',
        totalConceptsCount: exercises.length,
        filteredConceptsCount: exercises.length,
        conceptsWithBothLanguagesCount: exercises.length,
        conceptsWithoutCardsCount: 0,
        dueCardsCount: exercises.length,
      ),
    );
    debugSeedDisplayedWorkoutForTest(
      exercises: exercises,
      cardMode: cardMode,
      cardsToLearn: cardsToLearn,
    );
  }
}
