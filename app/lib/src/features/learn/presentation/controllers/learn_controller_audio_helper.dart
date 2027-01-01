import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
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

  /// The API's exercises, without the audio ones while the device is muted.
  static Future<List<Exercise>> playableExercises(
    List<dynamic>? exercisesList,
  ) async {
    if (exercisesList == null || exercisesList.isEmpty) return <Exercise>[];
    return playable(exercisesList, audible: await hasAudibleDeviceVolume());
  }

  /// [exercisesList] without the audio ones unless [audible].
  static List<Exercise> playable(List<dynamic>? exercisesList, {required bool audible}) =>
      (exercisesList ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((e) => audible || !audioExerciseApiTypes.contains(e['type']))
          .map(Exercise.fromJson)
          .toList();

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

  /// Fetches the clip of every learning lemma of [pack], one after another; never throws.
  static Future<void> keepPackAudio(LessonPack pack) async {
    final asked = <Object?>{};
    for (final lesson in pack.lessons) {
      for (final raw in lesson.exercises) {
        try {
          for (final lemma in _learningLemmasOf(Exercise.fromJson(raw))) {
            if (asked.add(lemma['id'])) await _prefetchOneLessonLemma(lemma);
          }
        } catch (_) {
          // An exercise that cannot be read has no clip to keep.
        }
      }
    }
  }

  static Future<void> _prefetchOneLessonLemma(
    Map<String, dynamic> lemma, {
    void Function({
      required int lemmaId,
      required String audioPath,
    })? onBackfill,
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
    onBackfill?.call(lemmaId: lemmaId, audioPath: url);
  }

  /// The lemma ids prefetching [exercises] would fetch audio for.
  @visibleForTesting
  static List<int> debugLemmaIdsOf(List<Exercise> exercises) => [
        for (final exercise in exercises)
          for (final lemma in _learningLemmasOf(exercise))
            if (lemma['id'] is int) lemma['id'] as int,
      ];

  static Iterable<Map<String, dynamic>> _learningLemmasOf(
      Exercise exercise) sync* {
    // A theory card has no lemma (and no audio yet).
    if (exercise.isTheory) return;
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
