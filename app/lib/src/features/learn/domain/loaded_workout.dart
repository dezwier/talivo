import 'package:archipelago/src/features/learn/domain/exercise.dart';

/// A workout as the API returned it: its concepts and exercises, and the counts the hub shows.
class LoadedWorkout {
  final List<Map<String, dynamic>> concepts;
  final List<Exercise> exercises;
  final String? nativeLanguage;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;

  const LoadedWorkout({
    required this.concepts,
    required this.exercises,
    required this.nativeLanguage,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
  });

  /// From a `/lessons/generate` response and the exercises made for its [concepts].
  factory LoadedWorkout.fromResponse(
    Map<String, dynamic> result, {
    required List<Map<String, dynamic>> concepts,
    required List<Exercise> exercises,
  }) =>
      LoadedWorkout(
        concepts: concepts,
        exercises: exercises,
        nativeLanguage: result['native_language'] as String?,
        totalConceptsCount: result['total_concepts_count'] as int? ?? 0,
        filteredConceptsCount: result['filtered_concepts_count'] as int? ?? 0,
        conceptsWithBothLanguagesCount:
            result['concepts_with_both_languages_count'] as int? ?? 0,
        conceptsWithoutCardsCount:
            result['concepts_without_cards_count'] as int? ?? 0,
        dueCardsCount: result['due_cards_count'] as int? ?? 0,
      );
}
