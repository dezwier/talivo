part of 'lesson_start_widget.dart';

extension _LessonStartWidgetActions on _LessonStartWidgetState {
  Widget _buildLearnHubBody({
    required Widget leitnerChart,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sessionCards = _buildSessionCards();
    final showFilter = widget.isOnline && widget.onFilterPressed != null;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sessionCards,
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
          child: Text(
            l10n.learnHubLearningBins,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface.withValues(alpha: 0.55),
                ),
          ),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 14,
                spreadRadius: 0.5,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Opacity(
                    opacity: 0.24,
                    child: Transform.scale(
                      scale: 1.12,
                      alignment: const Alignment(0.0, -0.55),
                      child: Image.asset(
                        _learnHubBackgroundAsset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.0, -0.55),
                      ),
                    ),
                  ),
                ),
              ),
              RepaintBoundary(
                key: _tutorialLeitnerKey,
                child: leitnerChart,
              ),
              if (showFilter)
                Positioned(
                  top: 8,
                  right: 8,
                  child: HeaderChipButton(
                    key: _tutorialFiltersKey,
                    icon: Icons.filter_list,
                    tooltip: l10n.filterFiltersTitle,
                    onPressed: widget.onFilterPressed,
                    size: 30,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    if (widget.sessionStatsRefreshing || _startingScenario != null) {
      return LearnPulseScope(child: body);
    }
    return body;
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

    return LearnHubSessionCards(
      dueCount: dueCardsCount,
      newAvailableCount: newCardsCount,
      practiceEligibleCount: practiceCount,
      masteredFraction: masteredFraction,
      firstNextReviewAt: widget.leitnerDistribution?.firstNextReviewAt,
      canStart: canStartAnyScenario,
      startingScenario: _startingScenario,
      countsRefreshing: widget.sessionStatsRefreshing,
      reviewTutorialKey: _tutorialDueKey,
      learnTutorialKey: _tutorialStartKey,
      practiceTutorialKey: _tutorialPracticeKey,
      onReview: () => start(LessonScenario.reviewCards),
      onLearn: () => start(LessonScenario.newCards),
      onPractice: () => start(LessonScenario.practiceCards),
    );
  }
}
