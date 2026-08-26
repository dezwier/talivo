part of 'lesson_start_widget.dart';

extension _LessonStartWidgetActions on _LessonStartWidgetState {
  Widget _buildLearnHubCard({
    required Widget leitnerChart,
    required bool isWideScreen,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttons = _buildHubActionButtons(context, isWideScreen: isWideScreen);
    final content = isWideScreen
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: RepaintBoundary(
                  key: _tutorialLeitnerKey,
                  child: leitnerChart,
                ),
              ),
              Expanded(child: buttons),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RepaintBoundary(
                key: _tutorialLeitnerKey,
                child: leitnerChart,
              ),
              buttons,
            ],
          );

    return Container(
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
          content,
        ],
      ),
    );
  }

  Widget _buildHubActionButtons(BuildContext context,
      {required bool isWideScreen}) {
    const rowSpacing = 10.0;
    final newCardsCount = widget.leitnerDistribution?.newConceptsCount ?? 0;
    final newCardsLessonSize =
        LessonScenarioRegistry.configFor(LessonScenario.newCards).cardsToLearn;
    final learningCardsCount =
        LessonCountsSummary.practiceEligibleCount(widget.leitnerDistribution);
    final practiceLessonSize = LessonScenarioRegistry.configFor(
      LessonScenario.practiceCards,
    ).cardsToLearn;
    final dueCardsCount =
        LessonCountsSummary.dueCount(widget.leitnerDistribution);
    final firstNextReviewAt = widget.leitnerDistribution?.firstNextReviewAt;
    final String? reviewDueTitleTimeSuffix = dueCardsCount == 0 &&
            firstNextReviewAt != null &&
            firstNextReviewAt.isAfter(DateTime.now())
        ? LessonCountsSummary.formatFirstNextReview(firstNextReviewAt)
        : null;

    // Per-button `scenarioCount` (from Leitner) gates each scenario; `cardCount` is concepts for the
    // current workout and is zero right after a learning-language switch until prefetch completes.
    final canStartAnyScenario =
        widget.onGenerateAndStartLesson != null && widget.isOnline;
    final l10n = AppLocalizations.of(context)!;

    Widget buildScenarioButton({
      required Key? tutorialKey,
      required LessonScenario scenario,
      required String label,
      required String subtitle,
      required IconData icon,
      required int scenarioCount,
      String? titleTimeSuffix,
      required Color tintColor,
    }) {
      final scenarioConfig = LessonScenarioRegistry.configFor(scenario);
      final isAnyStartInProgress = _startingScenario != null;
      final isStartingThisScenario = _startingScenario == scenario;
      final isEnabled =
          canStartAnyScenario && scenarioCount > 0 && !isAnyStartInProgress;
      return LearnHubActionButton(
        tutorialKey: tutorialKey,
        icon: icon,
        title: label,
        subtitle: subtitle,
        count: scenarioCount,
        titleTimeSuffix: titleTimeSuffix,
        tintColor: tintColor,
        isStarting: isStartingThisScenario,
        onPressed: isEnabled
            ? () async {
                await _startScenarioWithDelayedSpinner(
                  scenario: scenario,
                  action: () => widget.onGenerateAndStartLesson!(
                    scenarioConfig.cardsToLearn,
                    scenarioConfig.startCardMode,
                  ),
                );
              }
            : null,
      );
    }

    Widget buildCreateButton() {
      final isEnabled =
          widget.onCreatePressed != null && _startingScenario == null;
      return LearnHubActionButton(
        icon: Icons.edit,
        title: l10n.navCreate,
        subtitle: l10n.learnStartCreateCardsSmallPrint,
        tintColor: LearnHubActionButton.createTint,
        onPressed: isEnabled ? widget.onCreatePressed : null,
      );
    }

    return RepaintBoundary(
      key: _tutorialCountersKey,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isWideScreen ? 16.0 : 12.0,
          isWideScreen ? 14.0 : 4.0,
          isWideScreen ? 16.0 : 12.0,
          isWideScreen ? 14.0 : 12.0,
        ),
        child: _hubButtonGrid(
          spacing: rowSpacing,
          children: [
            if (widget.onCreatePressed != null) buildCreateButton(),
            buildScenarioButton(
              tutorialKey: _tutorialStartKey,
              scenario: LessonScenario.newCards,
              label: l10n.learnStartNewCards,
              subtitle: l10n.learnStartNewCardsSmallPrint(
                newCardsLessonSize,
              ),
              icon: Icons.view_carousel_rounded,
              scenarioCount: newCardsCount,
              tintColor: LearnHubActionButton.learnTint,
            ),
            buildScenarioButton(
              tutorialKey: _tutorialPracticeKey,
              scenario: LessonScenario.practiceCards,
              label: l10n.learnStartPracticeLearnedCards,
              subtitle: l10n.learnStartPracticeLearnedCardsSmallPrint(
                practiceLessonSize,
              ),
              icon: Icons.fitness_center_rounded,
              scenarioCount: learningCardsCount,
              tintColor: LearnHubActionButton.practiceTint,
            ),
            buildScenarioButton(
              tutorialKey: _tutorialDueKey,
              scenario: LessonScenario.reviewCards,
              label: l10n.learnStartReviewDueCards,
              subtitle: l10n.learnStartReviewDueCardsSmallPrint,
              icon: Icons.school_rounded,
              scenarioCount: dueCardsCount,
              titleTimeSuffix: reviewDueTitleTimeSuffix,
              tintColor: LearnHubActionButton.reviewTint,
            ),
          ],
        ),
      ),
    );
  }
}

Widget _hubButtonGrid({
  required double spacing,
  required List<Widget> children,
}) {
  final rows = <Widget>[];
  for (var i = 0; i < children.length; i += 2) {
    if (i > 0) rows.add(SizedBox(height: spacing));
    final right =
        i + 1 < children.length ? children[i + 1] : const SizedBox.shrink();
    rows.add(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: children[i]),
          SizedBox(width: spacing),
          Expanded(child: right),
        ],
      ),
    );
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: rows,
  );
}
