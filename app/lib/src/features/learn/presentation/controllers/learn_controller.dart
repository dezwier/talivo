import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/loaded_workout.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_results_helper.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart';

part 'learn_controller_filters.dart';
part 'learn_controller_packs.dart';

/// Main learn controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing LearnScreen.
class LearnController extends ChangeNotifier implements FilterState {
  final CardKind kind;
  final AuthProvider _authProvider;
  final LearnStateController _stateController;
  final LearnFilterController _filterController;
  final LearnLessonController _lessonController;
  late final _results = LessonResultsHelper(
      _authProvider, _lessonController, () => _stateController.cardMode,
      nativeLanguage: () => _stateController.nativeLanguage);
  String _searchQuery = '';

  (int, int)? _previousUserKey;
  int? _initializedUserId;
  Future<void>? _initializeInFlight;
  bool _disposed = false;

  /// The packs of [_packsPlace] by mode ([LearnControllerPacks]).
  final Map<String, LessonPack> _packs = {};
  _PackPlace? _packsPlace;
  Future<void> _packsLoaded = Future.value();

  /// The lesson fetched for the search text in use: in memory only, apart from the kept packs.
  LessonPack? _searchPack;

  /// The running pack fetches, by place, filters, mode and number of cards (null: a whole
  /// pack), with [_topUpsAsked] at their start: two moments do not fetch twice.
  final Map<(_PackPlace?, String, String, int?), ({int asked, Future<void> done})> _fetchesInFlight = {};
  int _topUpsAsked = 0;

  /// The checks of the outbox before a pack fetch that run now ([LearnControllerPacks]).
  int _outboxChecks = 0;

  /// [newAndReviewWait] when [_authProvider] last told of a change.
  bool _newAndReviewWaited;

  /// The API took the change of languages that waited, which held up the packs: LearnScreen loads.
  VoidCallback? onLanguageChangeSent;

  /// A pack was not fetched because a lesson waited to be sent: [_onLessonsSent] makes up for it.
  bool _topUpHeldBack = false;
  final _sentCount = LessonService.sentCount;

  /// The topics and saved filters of this user and language are in: LearnScreen sets it. Before
  /// that a pack would be fetched for the wrong cards, in place of a good one.
  bool filtersReady = false;

  /// The decks are not known: none kept on the device, and no connection to load them. Which
  /// filters a kept pack is for cannot be told then, so each is offered as it is.
  bool filtersUnknown = false;

  /// The pack's lesson on the hub or on screen; null for the lesson of one card.
  PackLesson? _hubLesson;

  /// The device's volume was up when last read.
  bool _deviceAudible = true;
  int? _accessibleCardCount;

  LearnController(
    this._authProvider, {
    required this.kind,
  })  : _newAndReviewWaited = _authProvider.languageChangeWaiting,
        _stateController = LearnStateController(),
        _filterController = LearnFilterController(_authProvider, kind: kind),
        _lessonController = LearnLessonController() {
    // Listen to all sub-controllers
    _stateController.addListener(notifyListeners);
    _filterController.addListener(notifyListeners);
    _lessonController.addListener(notifyListeners);

    // Initialize
    _previousUserKey = _authProvider.userDataKey;
    _authProvider.addListener(_onAuthChanged);
    _sentCount.addListener(_onLessonsSent);
    _updateUserDependentState();
    unawaited(sendSavedLessons());
  }

  /// A language switch made without a connection waits to be sent: what the device has of that pair
  /// may be from long ago, so New and Review do not start. Practice does.
  bool get newAndReviewWait => _authProvider.languageChangeWaiting;

  void _onAuthChanged() {
    final previousUserKey = _previousUserKey;
    final currentUserKey = _authProvider.userDataKey;
    final learningBefore = _stateController.learningLanguage;
    final nativeBefore = _stateController.nativeLanguage;

    _updateUserDependentState();

    final learningAfter = _stateController.learningLanguage;
    final nativeAfter = _stateController.nativeLanguage;

    final userChanged = previousUserKey != currentUserKey;
    final languageOnlyChange = !userChanged &&
        currentUserKey != null &&
        (learningBefore != learningAfter || nativeBefore != nativeAfter);

    // The packs of another user or language pair. What the hub displays stays
    // until LearnScreen arms its UI freeze, so it never paints an empty
    // cleared state mid-switch.
    unawaited(loadPacks());
    if (userChanged || languageOnlyChange) {
      filtersReady = false;
      filtersUnknown = false;
    }

    // Another account or deleted data: nothing of the previous one stays, and
    // LearnScreen initializes again (concepts and counts are empty).
    if (userChanged) {
      _initializedUserId = null;
      _accessibleCardCount = null;
      _topUpHeldBack = false;
      clearDisplayedStateForLanguageSwitch();
      if (previousUserKey == null) resetFiltersToDefault();
      unawaited(sendSavedLessons());
    }

    // With another pair (the change was refused), LearnScreen's switch loads it.
    if (_newAndReviewWaited && !newAndReviewWait && currentUserKey != null && !userChanged && !languageOnlyChange) {
      onLanguageChangeSent?.call();
    }
    _newAndReviewWaited = newAndReviewWait;

    _previousUserKey = currentUserKey;
    // Same-user language changes: LearnScreen freezes then clears display;
    // skip notify so we do not rebuild with a half-updated hub mid-switch.
    if (!languageOnlyChange) {
      notifyListeners();
    }
  }

  /// Clears hub workout/lesson display after Learn UI freeze is armed.
  void clearDisplayedStateForLanguageSwitch() {
    _results.keepAnswers(); // a lesson left this way still counts
    _stateController.clearConceptsAndExercises();
    _stateController.resetLessonState();
    _stateController.setCounts(
      totalConceptsCount: 0,
      filteredConceptsCount: 0,
      conceptsWithBothLanguagesCount: 0,
      conceptsWithoutCardsCount: 0,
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

  /// For the parts of this class.
  void _notify() => _disposed ? null : notifyListeners();

  @override
  void dispose() {
    _disposed = true;
    _authProvider.removeListener(_onAuthChanged);
    _sentCount.removeListener(_onLessonsSent);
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
  String? get errorHeldThroughLanguageSwitch =>
      _stateController.errorHeldThroughLanguageSwitch;
  bool get hasNoLearningLanguageError => _stateController.hasNoLearningLanguageError;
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

  /// Anything answered in the running lesson.
  bool get hasLessonAnswers => _lessonController.hasAnswers;

  // FilterState interface implementation — only the interface's members
  // live here; everything else is in `_LearnControllerFilters`.
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedWordTypes => _filterController.selectedWordTypes;

  // ============================================================================
  // Setters - delegate to sub-controllers
  // ============================================================================

  /// Fetches nothing: the packs kept without a search are not offered during one, and are again
  /// once it is cleared.
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _searchPack = null;
    notifyListeners();
    if (!_isSearching) unawaited(topUpHeldBackPacks()); // a search held those up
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
    if (_authProvider.currentUser != null && _lessonController.hasAnswers) {
      final future = _syncLessonToBackend();
      _lessonController.setDbUpdateFuture(future);
    }
  }

  Future<void> _syncLessonToBackend() => _results.record();

  /// Sends lessons the API does not have yet (started, resumed, signed in, connected again),
  /// then [then].
  Future<void> sendSavedLessons([VoidCallback? then]) async {
    await _results.sendSaved();
    then?.call();
  }

  /// The API took lessons, whoever sent them: a top-up they held back runs now. One that is at its
  /// check of the outbox goes on by itself.
  void _onLessonsSent() {
    if (!_topUpHeldBack || _outboxChecks > 0) return;
    _topUpHeldBack = false;
    unawaited(topUpPacks());
  }

  Future<void> dismissLesson({bool saveProgress = false}) async {
    unawaited(LemmaAudioService.stop());
    if (saveProgress &&
        _authProvider.currentUser != null &&
        _lessonController.hasAnswers) {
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
  }) {
    _lessonController.completeExerciseTracking(
      exercise,
      outcome,
      hintCount: hintCount,
      failureReason: failureReason,
    );
    if (_results.saveDraft()) _useUpHubLesson();
  }

  /// Backfill generated lemma audio URL across all in-memory lesson exercises.
  ///
  /// This lets discovery prefetch update subsequent exercises immediately.
  void backfillLemmaAudioInLesson({
    required int lemmaId,
    required String audioPath,
  }) {
    final path = audioPath.trim();
    if (path.isEmpty) return;
    _backfillLessonConcepts((concept) {
      final lemma = concept['learning_lemma'];
      if (lemma is! Map<String, dynamic> ||
          lemma['id'] != lemmaId ||
          (lemma['audio_path'] as String?)?.trim() == path) {
        return concept;
      }
      return {
        ...concept,
        'learning_lemma': {...lemma, 'audio_path': path},
      };
    });
  }

  /// Backfill a generated/uploaded concept image across all in-memory lesson exercises.
  ///
  /// Discovery updates the card locally first; later image exercises read
  /// [Exercise.concept]['image_url'] from this shared lesson payload.
  void backfillConceptImageInLesson({
    required int conceptId,
    required String imageUrl,
  }) {
    final url = imageUrl.trim();
    if (url.isEmpty) return;
    _backfillLessonConcepts((concept) =>
        conceptIdAsIntFromJson(concept) != conceptId ||
                (concept['image_url'] as String?)?.trim() == url
            ? concept
            : {...concept, 'image_url': url});
  }

  /// Runs [update] on every concept map of the lesson (each exercise's concept
  /// and its `all_concepts`); [update] returns its argument when unchanged.
  void _backfillLessonConcepts(
    Map<String, dynamic> Function(Map<String, dynamic> concept) update,
  ) {
    var anyChanged = false;
    final updated = _stateController.exercises.map((exercise) {
      var changed = false;
      Map<String, dynamic> apply(Map<String, dynamic> concept) {
        final out = update(concept);
        changed |= !identical(out, concept);
        return out;
      }

      final concept = apply(exercise.concept);
      var data = exercise.exerciseData;
      final all = data?['all_concepts'];
      if (all is List) {
        final allUpdated = [
          for (final c in all) c is Map<String, dynamic> ? apply(c) : c,
        ];
        if (changed) data = {...?data, 'all_concepts': allUpdated};
      }
      if (!changed) return exercise;
      anyChanged = true;
      return exercise.copyWith(concept: concept, exerciseData: data);
    }).toList();
    if (anyChanged) _stateController.setExercises(updated);
  }

  // ============================================================================
  // Card loading and workout generation
  // ============================================================================
  //
  // Where lessons come from lives in `LearnControllerPacks`;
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
        await loadPacks();
        await _showReviewOnHub();
      } else {
        _stateController.setLoading(false);
        // Only set error message if user is logged in but missing language
        // When logged out, allow UI to render with empty state
        if (_authProvider.currentUser != null) {
          _stateController.setNoLearningLanguageError();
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

  /// Total cards of [kind] the user can open in My cards: created, subscribed, or shared.
  /// Not affected by Learn/dictionary filters. Without an answer, the last one kept.
  Future<void> loadAccessibleCardCount() async {
    final user = _authProvider.currentUser;
    if (user == null) {
      if (_accessibleCardCount != null) {
        _accessibleCardCount = null;
        notifyListeners();
      }
      return;
    }
    final name = 'card_count_${kind.name}';
    final cache = ApiResponseCache.instance;
    // After a sign-out nothing is kept: it emptied this user's cache.
    bool isStale() => _disposed || _authProvider.currentUser?.id != user.id;
    try {
      int? count;
      try {
        count = await DictionaryService.instance.getConceptCountTotal(
          userId: user.id,
          kind: kind,
        );
        if (isStale()) return;
        await cache.set(name, user.id, '$count');
      } on NetworkException {
        count = _accessibleCardCount ?? int.tryParse(await cache.get(name, user.id) ?? '');
      }
      if (isStale()) return;
      if (_accessibleCardCount == count) return;
      _accessibleCardCount = count;
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint(
        'Error loading accessible card count: $error\n$stackTrace',
      );
    }
  }

  /// What could not be loaded does not matter any more: the hub loads again, or shows what is kept.
  void clearLoadError() {
    if (!hasNoLearningLanguageError) _stateController.setErrorMessage(null);
  }

  Future<void> refreshUser() async {
    _updateUserDependentState();
    // The language switch this is part of tops up the packs.
    if (_authProvider.currentUser != null &&
        _stateController.learningLanguage != null &&
        _stateController.learningLanguage!.isNotEmpty) {
      if (_stateController.hasNoLearningLanguageError) {
        _stateController.setErrorMessage(null);
      }
    }
  }

  /// Generates a lesson for exactly one concept from concept drawer. It replaces a lesson on
  /// screen (running, or its report) only once it is ready: a failed request leaves that alone.
  Future<bool> generateSingleConceptLesson({
    required int conceptId,
  }) async {
    if (newAndReviewWait) return false;
    if (_authProvider.currentUser == null ||
        _stateController.learningLanguage == null) {
      _stateController.setNoLearningLanguageError();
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

      if (result['success'] != true) {
        return _singleConceptLessonFailed(
            result['message'] as String? ?? 'Failed to load concept lesson');
      }

      final conceptsList = result['concepts'] as List<dynamic>?;
      final concepts = conceptsList
              ?.map((concept) => concept as Map<String, dynamic>)
              .toList() ??
          [];
      if (concepts.isEmpty) {
        return _singleConceptLessonFailed(
            'Could not start lesson for this concept');
      }

      final exercisesResult = await LearnService.generateExercises(
        concepts: concepts,
        cardMode: 'new',
        lessonFlow: 'drawer_single',
      );

      if (exercisesResult['success'] != true) {
        return _singleConceptLessonFailed(
            exercisesResult['message'] as String? ??
                'Failed to generate exercises');
      }

      final exercises = await LearnControllerAudioHelper.playableExercises(
          exercisesResult['exercises'] as List<dynamic>?);
      if (exercises.isEmpty) {
        return _singleConceptLessonFailed(
            'Could not start lesson for this concept');
      }

      _stateController.setRefreshing(false);
      if (newAndReviewWait) return false; // the language was switched meanwhile
      _results.keepAnswers(); // of a lesson this one replaces
      final workout = LoadedWorkout.fromResponse(result,
          concepts: concepts, exercises: exercises);
      _stateController.setConcepts(concepts);
      _stateController.setCardMode('new');
      _stateController.setActiveLessonScenario(LessonScenario.newCards);
      _stateController.setNativeLanguage(workout.nativeLanguage);
      _stateController.setCountsFrom(workout);
      _stateController.setExercises(exercises);
      _hubLesson = null;
      _stateController.resetLessonState();
      _lessonController.clearPerformance();
      _stateController.setErrorMessage(null);
      LearnControllerAudioHelper.prefetchLessonAudioFrom(
        exercises: _stateController.exercises,
        fromIndex: 0,
        onBackfill: backfillLemmaAudioInLesson,
      );
      return true;
    } catch (e) {
      return _singleConceptLessonFailed(
          'Error loading concept lesson: ${e.toString()}');
    }
  }

  /// A concept lesson could not be made: the hub shows [message] and no stale cards; a lesson
  /// on screen (or its report) stays as it is.
  bool _singleConceptLessonFailed(String message) {
    _stateController.setRefreshing(false);
    _stateController.setLoading(false);
    if (_stateController.lessonInProgress) return false;
    _stateController.setExercises([]);
    _stateController.setErrorMessage(message);
    return false;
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

  /// The filters in use as a pack keeps them.
  @visibleForTesting
  String get debugScope => _packScope();

  /// Keeps [pack], as after a top-up.
  @visibleForTesting
  void debugSeedPackForTest(LessonPack pack) {
    _packsPlace = _packPlace();
    _keepPack(pack);
  }
}
