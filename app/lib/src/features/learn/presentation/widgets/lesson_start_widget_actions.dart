part of 'lesson_start_widget.dart';

extension _LessonStartWidgetActions on _LessonStartWidgetState {
  Future<void> _startScenario(LessonScenario scenario) {
    final config = LessonScenarioRegistry.configFor(scenario);
    return _startScenarioWithDelayedSpinner(
      scenario: scenario,
      action: () => widget.onGenerateAndStartLesson!(
        config.cardsToLearn,
        config.startCardMode,
      ),
    );
  }

  Widget _buildLearnHubBody({
    required Widget leitnerChart,
    required List<Widget> banners,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sessionCards = _buildSessionCards();
    final showFilter = widget.isOnline && widget.onFilterPressed != null;
    final header = widget.header;
    final body = LearnHubFillColumn(
      flexIndex: header == null ? 2 : 3,
      flexMinHeight: _leitnerChartMinHeight,
      flexMaxHeight: _leitnerChartMaxHeight,
      children: [
        if (header != null) header,
        _hubRow(sessionCards, top: 16),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Text(
            l10n.learnHubLearningBins,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface.withValues(alpha: 0.55),
                ),
          ),
        ),
        _hubRow(Container(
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
        )),
        ...banners,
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
      onReview: () => _startScenario(LessonScenario.reviewCards),
      onLearn: () => _startScenario(LessonScenario.newCards),
      onPractice: () => _startScenario(LessonScenario.practiceCards),
    );
  }
}
