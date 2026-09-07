import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/constants/api_config.dart';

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

bool exerciseIdsEqual(dynamic id1, dynamic id2) {
  if (id1 == null || id2 == null) return false;
  return id1.toString() == id2.toString();
}

String? resolveAssetUrl(String? assetPath) {
  if (assetPath == null || assetPath.isEmpty) {
    return null;
  }
  if (assetPath.startsWith('http://') || assetPath.startsWith('https://')) {
    return assetPath;
  }
  final cleanUrl =
      assetPath.startsWith('/') ? assetPath.substring(1) : assetPath;
  return '${ApiConfig.baseUrl}/$cleanUrl';
}
