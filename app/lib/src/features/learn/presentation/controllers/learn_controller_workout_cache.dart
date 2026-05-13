part of 'learn_controller.dart';

extension _LearnControllerWorkoutCache on LearnController {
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
