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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            Positioned.fill(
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
            content,
          ],
        ),
      ),
    );
  }

  Widget _buildHubActionButtons(BuildContext context,
      {required bool isWideScreen}) {
    const buttonHeight = 58.0;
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

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // Per-button `scenarioCount` (from Leitner) gates each scenario; `cardCount` is concepts for the
    // current workout and is zero right after a learning-language switch until prefetch completes.
    final canStartAnyScenario =
        widget.onGenerateAndStartLesson != null && widget.isOnline;
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 14 : 15),
      fontWeight: FontWeight.w600,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 11 : 11.5),
      color: colorScheme.onSurface.withValues(alpha: 0.62),
      fontWeight: FontWeight.w400,
      height: 1.2,
    );
    const baseShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
    );
    // Nested inside the hub card: keep a light rim, skip the outer-card shadow.
    BoxDecoration learnHubButtonShell(Color fillColor) {
      return BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.2),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    final l10n = AppLocalizations.of(context)!;
    Widget buildButtonLabel({
      required IconData icon,
      required String title,
      required String subtitle,
      int? count,
      String? titleTimeSuffix,
      required Color foregroundColor,
    }) {
      final countStyle = labelStyle.copyWith(
        fontWeight: FontWeight.w500,
        color: foregroundColor.withValues(alpha: 0.55),
      );
      final titleStyle = labelStyle.copyWith(color: foregroundColor);
      final titleTimeStyle = titleStyle.copyWith(
        fontWeight: FontWeight.w500,
        color: foregroundColor.withValues(alpha: 0.55),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: foregroundColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: title, style: titleStyle),
                            if (titleTimeSuffix != null)
                              TextSpan(
                                text: ' $titleTimeSuffix',
                                style: titleTimeStyle,
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 6),
                      Text(count.toString(), style: countStyle),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: subtitleStyle?.copyWith(
                    color: foregroundColor.withValues(alpha: 0.62),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      );
    }

    Widget buildHubButton({
      required Key? tutorialKey,
      required VoidCallback? onPressed,
      Color? tintColor,
      required bool isEnabled,
      required bool isStarting,
      required Widget Function(Color foregroundColor) child,
    }) {
      final Color backgroundColor;
      if (!isEnabled) {
        backgroundColor = colorScheme.surfaceContainerHighest;
      } else if (tintColor == null) {
        backgroundColor = Color.alphaBlend(
          colorScheme.onSurface.withValues(
            alpha: theme.brightness == Brightness.light ? 0.12 : 0.16,
          ),
          theme.brightness == Brightness.light
              ? Colors.white
              : colorScheme.surface,
        );
      } else {
        backgroundColor = Color.alphaBlend(
          tintColor.withValues(alpha: 0.38),
          colorScheme.surface,
        );
      }
      final foregroundColor = isEnabled
          ? colorScheme.onSurface
          : colorScheme.onSurface.withValues(alpha: 0.45);
      return RepaintBoundary(
        key: tutorialKey,
        child: SizedBox(
          height: buttonHeight,
          width: double.infinity,
          child: Container(
            decoration: learnHubButtonShell(backgroundColor),
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, buttonHeight),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: baseShape,
                backgroundColor: backgroundColor,
                foregroundColor: foregroundColor,
                disabledForegroundColor: foregroundColor,
                disabledBackgroundColor: backgroundColor,
                elevation: 0,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
              ),
              child: isStarting
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(foregroundColor),
                      ),
                    )
                  : child(foregroundColor),
            ),
          ),
        ),
      );
    }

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
      final onPressed = isEnabled
          ? () async {
              await _startScenarioWithDelayedSpinner(
                scenario: scenario,
                action: () => widget.onGenerateAndStartLesson!(
                  scenarioConfig.cardsToLearn,
                  scenarioConfig.startCardMode,
                ),
              );
            }
          : null;

      return buildHubButton(
        tutorialKey: tutorialKey,
        onPressed: onPressed,
        tintColor: tintColor,
        isEnabled: isEnabled,
        isStarting: isStartingThisScenario,
        child: (foregroundColor) => buildButtonLabel(
          icon: icon,
          title: label,
          subtitle: subtitle,
          count: scenarioCount,
          titleTimeSuffix: titleTimeSuffix,
          foregroundColor: foregroundColor,
        ),
      );
    }

    Widget buildCreateButton() {
      final isEnabled =
          widget.onCreatePressed != null && _startingScenario == null;
      return buildHubButton(
        tutorialKey: null,
        onPressed: isEnabled ? widget.onCreatePressed : null,
        isEnabled: isEnabled,
        isStarting: false,
        child: (foregroundColor) => buildButtonLabel(
          icon: Icons.edit,
          title: l10n.navCreate,
          subtitle: l10n.learnStartCreateCardsSmallPrint,
          foregroundColor: foregroundColor,
        ),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onCreatePressed != null) ...[
              buildCreateButton(),
              const SizedBox(height: rowSpacing),
            ],
            buildScenarioButton(
              tutorialKey: _tutorialStartKey,
              scenario: LessonScenario.newCards,
              label: l10n.learnStartNewCards,
              subtitle: l10n.learnStartNewCardsSmallPrint(
                newCardsLessonSize,
              ),
              icon: Icons.view_carousel_rounded,
              scenarioCount: newCardsCount,
              tintColor: const Color(0xFF97B68A),
            ),
            const SizedBox(height: rowSpacing),
            buildScenarioButton(
              tutorialKey: _tutorialPracticeKey,
              scenario: LessonScenario.practiceCards,
              label: l10n.learnStartPracticeLearnedCards,
              subtitle: l10n.learnStartPracticeLearnedCardsSmallPrint(
                practiceLessonSize,
              ),
              icon: Icons.fitness_center_rounded,
              scenarioCount: learningCardsCount,
              tintColor: const Color(0xFF9CC8DB),
            ),
            const SizedBox(height: rowSpacing),
            buildScenarioButton(
              tutorialKey: _tutorialDueKey,
              scenario: LessonScenario.reviewCards,
              label: l10n.learnStartReviewDueCards,
              subtitle: l10n.learnStartReviewDueCardsSmallPrint,
              icon: Icons.school_rounded,
              scenarioCount: dueCardsCount,
              titleTimeSuffix: reviewDueTitleTimeSuffix,
              tintColor: const Color(0xFFEACB79),
            ),
          ],
        ),
      ),
    );
  }
}
