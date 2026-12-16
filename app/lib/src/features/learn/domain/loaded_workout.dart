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
}
