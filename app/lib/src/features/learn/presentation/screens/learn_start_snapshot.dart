import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

class LearnStartSnapshot {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int cardsToLearn;
  final String cardMode;
  final LeitnerDistribution? leitnerDistribution;
  final bool isLoadingLeitner;

  const LearnStartSnapshot({
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.cardsToLearn,
    required this.cardMode,
    required this.leitnerDistribution,
    required this.isLoadingLeitner,
  });

  factory LearnStartSnapshot.fromState({
    required LearnController controller,
    required LeitnerDistribution? leitnerDistribution,
    required bool isLoadingLeitner,
  }) {
    return LearnStartSnapshot(
      cardCount: controller.concepts.length,
      totalConceptsCount: controller.totalConceptsCount,
      filteredConceptsCount: controller.filteredConceptsCount,
      conceptsWithBothLanguagesCount: controller.conceptsWithBothLanguagesCount,
      conceptsWithoutCardsCount: controller.conceptsWithoutCardsCount,
      cardsToLearn: controller.cardsToLearn,
      cardMode: controller.cardMode,
      leitnerDistribution: leitnerDistribution,
      isLoadingLeitner: isLoadingLeitner,
    );
  }
}
