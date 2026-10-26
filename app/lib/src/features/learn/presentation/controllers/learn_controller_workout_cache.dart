part of 'learn_controller.dart';

extension LearnControllerWorkoutCache on LearnController {
  String _sortedCsv<T extends Comparable<dynamic>>(Iterable<T> values) {
    final sorted = values.toList()..sort();
    return sorted.join(',');
  }

  String _workoutScopeKey() {
    final user = _authProvider.currentUser;
    final userId = user?.id.toString() ?? 'none';
    final learningLanguage = _stateController.learningLanguage ?? '';
    final nativeLanguage = _stateController.nativeLanguage ?? '';
    final topicIds = _filterController.getEffectiveTopicIds();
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
    LearnControllerAudioHelper.prefetchLessonAudioFrom(
      exercises: _stateController.exercises,
      fromIndex: 0,
      onBackfill: backfillLemmaAudioInLesson,
    );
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

  void invalidateWorkoutsForModes(
    Iterable<String> cardModes, {
    bool clearDisplayed = false,
  }) {
    _syncWorkoutCacheScope();
    for (final mode in cardModes) {
      final cardsToLearn = _cardsToLearnForMode(mode);
      final key = _workoutCacheKey(cardMode: mode, cardsToLearn: cardsToLearn);
      _workoutCache.remove(key);
      _staleWorkoutKeys.add(key);
    }
    // Post-lesson refresh passes clearDisplayed while a dictionary "learn this
    // word" lesson can already be on screen. That lesson is not part of the
    // hub cache; wiping it drops the cards and any answers not yet synced.
    if (clearDisplayed && !_stateController.isLessonActive) {
      _stateController.clearConceptsAndExercises();
      _stateController.resetLessonState();
      _lessonController.clearPerformance();
    }
  }

  /// Wait until hub prefetch started by a post-lesson refresh has finished.
  ///
  /// Those tasks are not covered by the refresh future. A single-concept
  /// lesson that starts while one is still applying would be replaced by the
  /// hub workout.
  Future<void> waitForWorkoutPrefetch() async {
    final seen = <Future<void>>{};
    while (true) {
      final pending =
          _prefetchInFlight.values.where((future) => seen.add(future)).toList();
      if (pending.isEmpty) return;
      await Future.wait(pending.map((future) async {
        try {
          await future;
        } catch (_) {
          // A failed hub prefetch must not block the lesson the user asked for.
        }
      }));
    }
  }

  void invalidateAllWorkouts() {
    _syncWorkoutCacheScope();
    for (final key in _workoutCache.keys.toList()) {
      _staleWorkoutKeys.add(key);
    }
    _workoutCache.clear();
    _prefetchInFlight.clear();
  }

  void _applyLearnedWorkoutToHubIfReady({
    required String mode,
    required int cardsToLearn,
    required _LoadedWorkout payload,
  }) {
    if (mode != 'learned' || _stateController.isLessonActive) return;
    _applyWorkoutToState(
      payload: payload,
      cardMode: mode,
      cardsToLearn: cardsToLearn,
    );
  }

  Future<void> prefetchWorkoutsForModes({
    required Iterable<String> cardModes,
    int? cardsToLearn,
  }) async {
    _syncWorkoutCacheScope();
    final user = _authProvider.currentUser;
    final learningLanguage = _stateController.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return;
    }

    // Serialize generates so a burst of new/learned/practice cannot convoy
    // on the single API process. Callers already put `learned` first.
    for (final mode in cardModes) {
      final effectiveCardsToLearn = cardsToLearn ?? _cardsToLearnForMode(mode);
      final cacheKey =
          _workoutCacheKey(cardMode: mode, cardsToLearn: effectiveCardsToLearn);
      if (_workoutCache.containsKey(cacheKey)) {
        continue;
      }
      final existing = _prefetchInFlight[cacheKey];
      if (existing != null) {
        await existing;
        continue;
      }
      final task = () async {
        try {
          final scopeAtStart = _workoutCacheScopeKey;
          final loaded = await _fetchWorkout(
            requestedMode: mode,
            cardsToLearn: effectiveCardsToLearn,
          );
          if (loaded != null && scopeAtStart == _workoutCacheScopeKey) {
            _putWorkoutCache(
              cardMode: mode,
              cardsToLearn: effectiveCardsToLearn,
              payload: loaded,
            );
            _applyLearnedWorkoutToHubIfReady(
              mode: mode,
              cardsToLearn: effectiveCardsToLearn,
              payload: loaded,
            );
          }
        } finally {
          _prefetchInFlight.remove(cacheKey);
        }
      }();
      _prefetchInFlight[cacheKey] = task;
      await task;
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
    final maxN = includeNewCards
        ? LessonScenarioRegistry.newCards.cardsToLearn
        : cardsToLearn;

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
      cardKinds: getEffectiveCardKinds(),
      wordTypes: getEffectiveWordTypes(),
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
    final hasAudibleVolume =
        await LearnControllerAudioHelper.hasAudibleDeviceVolume();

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
      final filteredExercisesList =
          LearnControllerAudioHelper.filterAudioExercisesByVolume(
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
      // An empty cached workout is a miss: Leitner can show due cards (yellow
      // review button) after time passed in another lesson, while the review
      // cache still holds the empty prefetch from before those cards were due.
      if (cached != null && cached.exercises.isNotEmpty) {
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
    final cached = _getWorkoutCache(
      cardMode: cardMode,
      cardsToLearn: cardsToLearn,
    );
    if (cached == null) {
      return false;
    }

    final requestedScenario = _resolveScenarioFromRequestedMode(cardMode);
    // Sync in-memory exercises from cache so a completed lesson cannot restart
    // with the previous workout still loaded in state.
    _applyWorkoutToState(
      payload: cached,
      cardMode: cardMode,
      cardsToLearn: cardsToLearn,
    );
    if (_stateController.exercises.isEmpty) return false;
    if (_stateController.cardsToLearn != cardsToLearn) return false;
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
