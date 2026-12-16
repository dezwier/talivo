import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';

/// A workout as the API returned it: its concepts, word exercises and theory cards, and the counts
/// the hub shows.
class LoadedWorkout {
  final List<Map<String, dynamic>> concepts;
  final List<Exercise> exercises;
  final List<TheoryCard> theoryCards;
  final String? nativeLanguage;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;

  const LoadedWorkout({
    required this.concepts,
    required this.exercises,
    this.theoryCards = const [],
    required this.nativeLanguage,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
  });

  /// The lesson's theory cards that have a question this app can ask, question first.
  static List<TheoryCard> askableTheoryCards(Object? raw) => [
        if (raw is List)
          for (final card in raw)
            if (card is TheoryCard && card.question != null) card.questionFirst(),
      ];
}
