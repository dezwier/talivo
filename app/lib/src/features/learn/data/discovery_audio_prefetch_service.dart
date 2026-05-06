import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';

class DiscoveryAudioPrefetchResult {
  final int lemmaId;
  final String audioPath;

  const DiscoveryAudioPrefetchResult({
    required this.lemmaId,
    required this.audioPath,
  });
}

/// Handles best-effort audio prefetch for discovery exercises.
class DiscoveryAudioPrefetchService {
  static Future<DiscoveryAudioPrefetchResult?> prefetchForExercise(
    Exercise exercise,
  ) async {
    final learningLemma = exercise.concept['learning_lemma'];
    if (learningLemma is! Map<String, dynamic>) {
      return null;
    }

    final lemmaId = learningLemma['id'] as int?;
    if (lemmaId == null) {
      return null;
    }

    final existingAudioPath = (learningLemma['audio_path'] as String?)?.trim();
    if (existingAudioPath != null && existingAudioPath.isNotEmpty) {
      return DiscoveryAudioPrefetchResult(
        lemmaId: lemmaId,
        audioPath: existingAudioPath,
      );
    }

    final term = learningLemma['translation'] as String?;
    final description = learningLemma['description'] as String?;
    final languageCode = learningLemma['language_code'] as String?;

    final result = await LemmaAudioService.generateAudio(
      lemmaId: lemmaId,
      term: term,
      description: description,
      languageCode: languageCode,
      useTermOverride: false,
    );

    if (result['success'] != true) {
      return null;
    }
    final audioUrl = (result['audioUrl'] as String?)?.trim();
    if (audioUrl == null || audioUrl.isEmpty) {
      return null;
    }

    return DiscoveryAudioPrefetchResult(
      lemmaId: lemmaId,
      audioPath: audioUrl,
    );
  }
}
