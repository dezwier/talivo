part of 'learn_controller.dart';

extension LearnControllerAudio on LearnController {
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
      return type == null ||
          !LearnController._audioExerciseApiTypes.contains(type);
    }).toList();
  }

  void _prefetchLessonAudioFrom({required int fromIndex, int maxLemmas = 6}) {
    final exercises = _stateController.exercises;
    if (fromIndex < 0 || fromIndex >= exercises.length) return;
    var queued = 0;
    for (var i = fromIndex; i < exercises.length && queued < maxLemmas; i++) {
      for (final lemma in _learningLemmasOf(exercises[i])) {
        final lemmaId = lemma['id'];
        if (lemmaId is! int || lemmaId == 0) continue;
        queued++;
        unawaited(_prefetchOneLessonLemma(lemma));
        if (queued >= maxLemmas) break;
      }
    }
  }

  Future<void> _prefetchOneLessonLemma(Map<String, dynamic> lemma) async {
    final lemmaId = lemma['id'];
    if (lemmaId is! int || lemmaId == 0) return;
    final url = await LemmaAudioService.prefetchLemma(
      lemmaId: lemmaId,
      audioPath: lemma['audio_path'] as String?,
      term: lemma['translation'] as String?,
      description: lemma['description'] as String?,
      languageCode: lemma['language_code'] as String?,
      useTermOverride: true,
    );
    if (url == null || url.isEmpty) return;
    backfillLemmaAudioInLesson(lemmaId: lemmaId, audioPath: url);
  }

  static Iterable<Map<String, dynamic>> _learningLemmasOf(
      Exercise exercise) sync* {
    final primary = exercise.concept['learning_lemma'];
    if (primary is Map<String, dynamic>) yield primary;
    final allConcepts = exercise.exerciseData?['all_concepts'];
    if (allConcepts is! List) return;
    for (final raw in allConcepts) {
      if (raw is! Map<String, dynamic>) continue;
      final lemma = raw['learning_lemma'];
      if (lemma is Map<String, dynamic>) yield lemma;
    }
  }
}
