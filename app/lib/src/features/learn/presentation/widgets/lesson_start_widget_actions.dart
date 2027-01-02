part of 'lesson_start_widget.dart';

extension _LessonStartWidgetActions on _LessonStartWidgetState {
  Widget _buildLearnHubBody({
    required Widget leitnerChart,
    required List<Widget> banners,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final showFilter = widget.onFilterPressed != null;
    final body = LearnHubLayout(
      header: widget.header,
      sessionCards: _buildSessionCards(),
      chart: leitnerChart,
      chartKey: _tutorialLeitnerKey,
      chartAction: showFilter
          ? HeaderChipButton(
              key: _tutorialFiltersKey,
              icon: Icons.filter_list,
              tooltip: l10n.filterFiltersTitle,
              onPressed: widget.onFilterPressed,
              badge: widget.filterActive,
              size: 30,
            )
          : null,
      footer: banners,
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
    final dueCardsCount = (widget.usesKept ? widget.keptDueCards : null) ??
        LessonCountsSummary.dueCount(widget.leitnerDistribution);
    final graduatedCount =
        LessonCountsSummary.graduatedCount(widget.leitnerDistribution);
    final learningCount =
        LessonCountsSummary.learningCount(widget.leitnerDistribution);
    final totalOwned = newCardsCount + learningCount + graduatedCount;
    final masteredFraction =
        totalOwned <= 0 ? 0.0 : graduatedCount / totalOwned;
    final canStartAnyScenario = widget.onGenerateAndStartLesson != null;
    int keptFor(LessonScenario scenario) =>
        widget.keptCards?.call(LessonScenarioRegistry.configFor(scenario).startCardMode) ?? 0;
    final kept = widget.usesKept
        ? (
            review: keptFor(LessonScenario.reviewCards),
            learn: keptFor(LessonScenario.newCards),
            practice: keptFor(LessonScenario.practiceCards),
          )
        : null;

    Future<void> start(LessonScenario scenario) {
      final config = LessonScenarioRegistry.configFor(scenario);
      return _startScenarioWithDelayedSpinner(
        scenario: scenario,
        action: () => widget.onGenerateAndStartLesson!(config.startCardMode),
      );
    }

    Widget cards({FreePackProgress? pack, VoidCallback? onUnlock}) =>
        LearnHubSessionCards(
          unlock: pack == null || onUnlock == null
              ? null
              : (
                  title: AppLocalizations.of(context)!.packFinishedTitle(pack.pack),
                  subtitle: '${pack.next} · ${AppLocalizations.of(context)!.premiumMember}',
                  action: AppLocalizations.of(context)!.premiumUnlock(pack.next),
                  onPressed: onUnlock,
                ),
          dueCount: dueCardsCount,
          newAvailableCount: newCardsCount,
          practiceEligibleCount: practiceCount,
          masteredFraction: masteredFraction,
          started: learningCount + graduatedCount > 0,
          firstNextReviewAt: widget.leitnerDistribution?.firstNextReviewAt,
          canStart: canStartAnyScenario,
          kept: kept,
          isOnline: widget.isOnline,
          newWaits: widget.isHeldBack?.call('new') ?? false,
          reviewWaits: widget.isHeldBack?.call('learned') ?? false,
          startingScenario: _startingScenario,
          countsRefreshing: widget.sessionStatsRefreshing,
          reviewTutorialKey: _tutorialDueKey,
          learnTutorialKey: _tutorialStartKey,
          practiceTutorialKey: _tutorialPracticeKey,
          onReview: () => start(LessonScenario.reviewCards),
          onLearn: () => start(LessonScenario.newCards),
          onPractice: () => start(LessonScenario.practiceCards),
        );

    // The free pack and the one after it are vocab: Phrases has none.
    if (widget.kind != CardKind.words) return cards();
    return FreePackBuilder(
      newCount: widget.leitnerDistribution?.newConceptsCount,
      refreshing: widget.sessionStatsRefreshing,
      builder: (_, pack, onUnlock) => cards(pack: pack, onUnlock: onUnlock),
    );
  }
}
