enum LessonScenario {
  reviewCards,
  newCards,
  practiceCards,
}

class LessonScenarioConfig {
  final LessonScenario scenario;
  final String displayName;
  final String iconName;
  final String startCardMode;
  final int cardsToLearn;

  const LessonScenarioConfig({
    required this.scenario,
    required this.displayName,
    required this.iconName,
    required this.startCardMode,
    required this.cardsToLearn,
  });
}

class LessonScenarioRegistry {
  static const LessonScenarioConfig reviewCards = LessonScenarioConfig(
    scenario: LessonScenario.reviewCards,
    displayName: 'Review lesson',
    iconName: 'history',
    startCardMode: 'learned',
    cardsToLearn: 10,
  );

  static const LessonScenarioConfig newCards = LessonScenarioConfig(
    scenario: LessonScenario.newCards,
    displayName: 'New lesson',
    iconName: 'auto_awesome',
    startCardMode: 'new',
    cardsToLearn: 10,
  );

  static const LessonScenarioConfig practiceCards = LessonScenarioConfig(
    scenario: LessonScenario.practiceCards,
    displayName: 'Practice lesson',
    iconName: 'fitness_center',
    startCardMode: 'practice',
    cardsToLearn: 20,
  );

  static const Map<LessonScenario, LessonScenarioConfig> _configByScenario = {
    LessonScenario.reviewCards: reviewCards,
    LessonScenario.newCards: newCards,
    LessonScenario.practiceCards: practiceCards,
  };

  static LessonScenarioConfig configFor(LessonScenario scenario) =>
      _configByScenario[scenario]!;

  static LessonScenario resolveForStart({
    required int dueCardsCount,
    required int newCardsCount,
    required int learningCardsCount,
  }) {
    if (dueCardsCount > 0) {
      return LessonScenario.reviewCards;
    }
    if (newCardsCount > 0) {
      return LessonScenario.newCards;
    }
    if (learningCardsCount > 0) {
      return LessonScenario.practiceCards;
    }
    // Default to new flow if everything is empty.
    return LessonScenario.newCards;
  }
}
