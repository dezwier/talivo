part of 'learn_controller.dart';

/// Filter-related mutation and effective-value methods for [LearnController].
///
/// The three [FilterState] interface getters (`selectedTopicIds`,
/// `showLemmasWithoutTopic`, `selectedLearningStatus`) stay on the class
/// because they implement an interface; everything else delegates to
/// [LearnFilterController] and lives here so the controller body can focus on
/// lesson/workout orchestration.
extension LearnControllerFilters on LearnController {
  // Filter passthroughs used for API params (getEffective*), not in filter sheet UI.
  bool get hasImages => _filterController.hasImages;
  bool get hasNoImages => _filterController.hasNoImages;
  bool get hasAudio => _filterController.hasAudio;
  bool get hasNoAudio => _filterController.hasNoAudio;
  bool get isComplete => _filterController.isComplete;
  bool get isIncomplete => _filterController.isIncomplete;
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  Set<String> get selectedLearningScriptCodes =>
      _filterController.selectedLearningScriptCodes;
  int? get totalConceptsWithoutTopic =>
      _filterController.totalConceptsWithoutTopic;

  /// Loads how many of the user's cards have no topic (same source as dictionary).
  Future<void> refreshTotalConceptsWithoutTopic() async {
    final user = _authProvider.currentUser;
    final learningLanguage = _stateController.learningLanguage;
    if (user == null ||
        learningLanguage == null ||
        learningLanguage.isEmpty) {
      _filterController.setTotalConceptsWithoutTopic(null);
      return;
    }
    final visible = <String>[];
    final native = user.langNative;
    if (native.isNotEmpty) visible.add(native);
    if (learningLanguage.isNotEmpty && learningLanguage != native) {
      visible.add(learningLanguage);
    }
    if (visible.isEmpty) visible.add('en');
    try {
      final result = await DictionaryService.instance.getDictionary(
        userId: user.id,
        page: 1,
        pageSize: 1,
        visibleLanguageCodes: visible,
      );
      _filterController.setTotalConceptsWithoutTopic(
        result['total_concepts_without_topic'] as int?,
      );
    } catch (_) {
      // Keep previous count on failure.
    }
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
  }) {
    final hadDisplayedWorkout = _stateController.exercises.isNotEmpty;
    // Filter changes (auto topic expand, prefs clamp, etc.) must not wipe an
    // in-progress lesson or report-card performances before they sync.
    final preserveInProgressLesson = _stateController.isLessonActive ||
        _stateController.showReportCard;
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
    if (hadDisplayedWorkout && !preserveInProgressLesson) {
      _stateController.clearConceptsAndExercises();
      _stateController.resetLessonState();
      _lessonController.clearPerformance();
    }
  }

  void resetFiltersToDefault() {
    _filterController.resetFiltersToDefault();
    _clearWorkoutCache();
  }

  List<int> getEffectiveTopicIds() => _filterController.getEffectiveTopicIds();
  String? getEffectiveLeitnerBinsForUser() =>
      _filterController.getEffectiveLeitnerBinsForUser();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() =>
      _filterController.getEffectiveLearningStatus();
  List<String>? getEffectiveLearningScriptCodes() =>
      _filterController.getEffectiveLearningScriptCodes();
}
