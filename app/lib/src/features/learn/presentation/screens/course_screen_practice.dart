part of 'course_screen.dart';

extension _CourseBodyPractice on _CourseBodyState {
  Future<void> _loadPracticeProgress() async {
    final pairAtStart = CoursePracticeProgressStore.pairKey(
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
    );
    final keys = await CoursePracticeProgressStore.load(
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
    );
    if (!mounted) return;
    final pairNow = CoursePracticeProgressStore.pairKey(
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
    );
    if (pairAtStart == null || pairAtStart != pairNow) return;
    _mutateCourseBodyState(() => _completedPracticeKeys = keys);
  }

  Future<void> _completePractice(
    String key, {
    required String? openedPairKey,
  }) async {
    final opened = CoursePracticeProgressStore.splitPair(openedPairKey);
    if (opened == null) return;
    final persisted = await CoursePracticeProgressStore.load(
      learningLanguageCode: opened.learning,
      nativeLanguageCode: opened.native,
    );
    if (!mounted) return;
    final next = {...persisted, key};
    await CoursePracticeProgressStore.save(
      learningLanguageCode: opened.learning,
      nativeLanguageCode: opened.native,
      keys: next,
    );
    if (!mounted) return;
    if (!CoursePracticeProgressStore.shouldPersistCompletion(
      openedPairKey: openedPairKey,
      currentLearningLanguageCode: widget.learningLanguageCode,
      currentNativeLanguageCode: widget.nativeLanguageCode,
    )) {
      return;
    }
    _mutateCourseBodyState(() => _completedPracticeKeys = next);
  }
}
