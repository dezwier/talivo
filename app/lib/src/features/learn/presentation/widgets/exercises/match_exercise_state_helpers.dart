import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';

List<Map<String, dynamic>> extractAllExerciseConcepts(
  Exercise exercise, {
  bool Function(Map<String, dynamic> concept)? predicate,
}) {
  final allConceptsData =
      exercise.exerciseData?['all_concepts'] as List<dynamic>?;
  if (allConceptsData == null) {
    return <Map<String, dynamic>>[];
  }

  final parsed =
      allConceptsData.map((entry) => entry as Map<String, dynamic>).toList();
  if (predicate == null) {
    return parsed;
  }
  return parsed.where(predicate).toList();
}

bool didExerciseIdentityChange(Exercise previous, Exercise next) {
  if (previous.id != next.id) {
    return true;
  }
  return !conceptIdsEqual(previous.concept.conceptId, next.concept.conceptId);
}
