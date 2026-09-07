import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';

/// Builds the concept JSON shape the exercise widgets read.
///
/// The widgets navigate `concept['learning_lemma']` / `concept['native_lemma']`
/// maps rather than a typed model, so tests need the raw shape. Image and audio
/// paths default to null to keep widget tests free of network access.
Map<String, dynamic> conceptFixture({
  required int id,
  required String learningTerm,
  String? description,
  String? nativeTerm,
  String? imagePath,
  String? imageUrl,
  String? audioPath,
  String learningLanguageCode = 'es',
  String nativeLanguageCode = 'en',
}) {
  return <String, dynamic>{
    'id': id,
    'concept_id': id,
    'image_path': imagePath,
    'image_url': imageUrl ?? imagePath,
    'learning_lemma': <String, dynamic>{
      'id': id * 10,
      'term': learningTerm,
      // The cards read `translation` for the displayed phrase.
      'translation': learningTerm,
      'description': description,
      'audio_path': audioPath,
      'language_code': learningLanguageCode,
    },
    if (nativeTerm != null)
      'native_lemma': <String, dynamic>{
        'id': id * 10 + 1,
        'term': nativeTerm,
        'translation': nativeTerm,
        'language_code': nativeLanguageCode,
      },
  };
}

/// Builds a match-style [Exercise]: [target] is the correct answer and
/// [options] become `exerciseData['all_concepts']`.
Exercise matchExerciseFixture({
  required ExerciseType type,
  required Map<String, dynamic> target,
  required List<Map<String, dynamic>> options,
  String id = 'ex-1',
}) {
  return Exercise(
    id: id,
    type: type,
    concept: target,
    exerciseData: <String, dynamic>{'all_concepts': options},
  );
}
