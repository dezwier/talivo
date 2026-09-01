part of 'lesson_start_widget.dart';

extension _LessonStartWidgetActions on _LessonStartWidgetState {
  Widget _buildLearnHubBody({
    required Widget leitnerChart,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final sessionCards = _buildSessionCards();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sessionCards,
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: RepaintBoundary(
            key: _tutorialLeitnerKey,
            child: leitnerChart,
          ),
        ),
      ],
    );
  }

  Widget _buildSessionCards() {
    final newCardsCount = widget.leitnerDistribution?.newConceptsCount ?? 0;
    final practiceCount =
        LessonCountsSummary.practiceEligibleCount(widget.leitnerDistribution);
    final dueCardsCount =
        LessonCountsSummary.dueCount(widget.leitnerDistribution);
    final graduatedCount =
        LessonCountsSummary.graduatedCount(widget.leitnerDistribution);
    final learningCount =
        LessonCountsSummary.learningCount(widget.leitnerDistribution);
    final totalOwned = newCardsCount + learningCount + graduatedCount;
    final masteredFraction =
        totalOwned <= 0 ? 0.0 : graduatedCount / totalOwned;
    final canStartAnyScenario =
        widget.onGenerateAndStartLesson != null && widget.isOnline;

    Future<void> start(LessonScenario scenario) {
      final config = LessonScenarioRegistry.configFor(scenario);
      return _startScenarioWithDelayedSpinner(
        scenario: scenario,
        action: () => widget.onGenerateAndStartLesson!(
          config.cardsToLearn,
          config.startCardMode,
        ),
      );
    }

    return RepaintBoundary(
      key: _tutorialCountersKey,
      child: LearnHubSessionCards(
        dueCount: dueCardsCount,
        newAvailableCount: newCardsCount,
        practiceEligibleCount: practiceCount,
        masteredFraction: masteredFraction,
        firstNextReviewAt: widget.leitnerDistribution?.firstNextReviewAt,
        canStart: canStartAnyScenario,
        startingScenario: _startingScenario,
        reviewTutorialKey: _tutorialDueKey,
        learnTutorialKey: _tutorialStartKey,
        practiceTutorialKey: _tutorialPracticeKey,
        onReview: () => start(LessonScenario.reviewCards),
        onLearn: () => start(LessonScenario.newCards),
        onPractice: () => start(LessonScenario.practiceCards),
      ),
    );
  }
}
