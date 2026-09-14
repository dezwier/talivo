import 'dart:async';

import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:volume_controller/volume_controller.dart';

/// Volume-aware audio exercise filtering and lesson lemma prefetch.
class LearnControllerAudioHelper {
  static const Set<String> audioExerciseApiTypes = {
    'match_audio_image',
    'match_image_audio',
  };

  static Future<bool> hasAudibleDeviceVolume() async {
    try {
      final volume = await VolumeController.instance.getVolume();
      return volume > 0;
    } catch (_) {
      // If platform volume check fails, keep current behavior.
      return true;
    }
  }

  static List<Map<String, dynamic>>? filterAudioExercisesByVolume({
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
      return type == null || !audioExerciseApiTypes.contains(type);
    }).toList();
  }

  static void prefetchLessonAudioFrom({
    required List<Exercise> exercises,
    required int fromIndex,
    required void Function({
      required int lemmaId,
      required String audioPath,
    }) onBackfill,
    int maxLemmas = 6,
  }) {
    if (fromIndex < 0 || fromIndex >= exercises.length) return;
    var queued = 0;
    for (var i = fromIndex; i < exercises.length && queued < maxLemmas; i++) {
      for (final lemma in _learningLemmasOf(exercises[i])) {
        final lemmaId = lemma['id'];
        if (lemmaId is! int || lemmaId == 0) continue;
        queued++;
        unawaited(
          _prefetchOneLessonLemma(lemma, onBackfill: onBackfill),
        );
        if (queued >= maxLemmas) break;
      }
    }
  }

  static Future<void> _prefetchOneLessonLemma(
    Map<String, dynamic> lemma, {
    required void Function({
      required int lemmaId,
      required String audioPath,
    }) onBackfill,
  }) async {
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
    onBackfill(lemmaId: lemmaId, audioPath: url);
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
