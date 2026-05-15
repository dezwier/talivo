import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';

/// Widget that displays a start screen for the lesson
class LessonStartWidget extends StatefulWidget {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;
  final int cardsToLearn;
  final String cardMode; // 'new', 'learned', or 'practice'
  /// When true, shows the "Cards per Bin" heading + info icon above the Leitner chart.
  final bool showReadyToLearnHeader;

  /// Monotonic run id used to trigger the tutorial overlay from outside.
  final int? tutorialRunId;
  final ValueChanged<int>? onCardsToLearnChanged;
  final VoidCallback? onFilterPressed;
  final ValueChanged<LeitnerBinData>? onLeitnerBinTap;
  final void Function(int cardsToLearn, String cardMode)? onSettingsChanged;
  final Future<void> Function(int cardsToLearn, String cardMode)?
      onGenerateAndStartLesson;
  final void Function(Map<String, dynamic> Function() getCurrentSettings)?
      onGetCurrentSettingsReady;
  final LeitnerDistribution? leitnerDistribution;
  final int? userId;
  final VoidCallback? onNavigateToProfile;
  final VoidCallback? onRefreshLeitner;
  final bool isLoadingLeitner;
  final int? intervalStartHours;
  final VoidCallback? onConfigUpdated;
  final bool isOnline;

  const LessonStartWidget({
    super.key,
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
    required this.cardsToLearn,
    required this.cardMode,
    this.showReadyToLearnHeader = true,
    this.tutorialRunId,
    this.onCardsToLearnChanged,
    this.onFilterPressed,
    this.onLeitnerBinTap,
    this.onSettingsChanged,
    this.onGenerateAndStartLesson,
    this.onGetCurrentSettingsReady,
    this.leitnerDistribution,
    this.userId,
    this.onNavigateToProfile,
    this.onRefreshLeitner,
    this.isLoadingLeitner = false,
    this.intervalStartHours,
    this.onConfigUpdated,
    this.isOnline = true,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  static const _learnHubBackgroundAsset =
      'assets/images/learn_hub_background.png';
  final _tutorialLeitnerKey = GlobalKey();
  final _tutorialCountersKey = GlobalKey();
  final _tutorialFiltersKey = GlobalKey();
  final _tutorialStartKey = GlobalKey();
  final _tutorialPracticeKey = GlobalKey();
  final _tutorialDueKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  LessonScenario? _startingScenario;
  int _startScenarioRequestToken = 0;

  Future<void> _startScenarioWithDelayedSpinner({
    required LessonScenario scenario,
    required Future<void> Function() action,
  }) async {
    final requestToken = ++_startScenarioRequestToken;
    final spinnerDelay = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || requestToken != _startScenarioRequestToken) return;
      setState(() => _startingScenario = scenario);
    });
    try {
      await action();
    } finally {
      spinnerDelay.cancel();
      if (!mounted || requestToken != _startScenarioRequestToken) return;
      setState(() => _startingScenario = null);
    }
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startLearnTutorial() {
    void start() {
      if (!mounted) return;
      _tutorialStep = 0;
      _showTutorialStep();
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    final isBuildLocked = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (isBuildLocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => start());
      return;
    }
    start();
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final l10n = AppLocalizations.of(context)!;
    final config = TutorialStepConfig(
      messages: [
        l10n.learnTutorialIntro,
        l10n.learnTutorialBins,
        l10n.learnTutorialFilterButton,
        l10n.learnTutorialCounters,
        l10n.learnTutorialLearnBinButton,
        l10n.learnTutorialPracticeButton,
        l10n.learnTutorialDueButton,
      ],
      keys: [
        _tutorialLeitnerKey,
        _tutorialFiltersKey,
        _tutorialCountersKey,
        _tutorialStartKey,
        _tutorialPracticeKey,
        _tutorialDueKey,
      ],
    );
    if (_tutorialStep > 0 && _tutorialStep > config.keys.length) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _tutorialStep = newStep;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  Widget _buildFilterAndStartRow(BuildContext context,
      {required bool isWideScreen}) {
    const buttonHeight = 58.0;
    const rowSpacing = 10.0;
    final newCardsCount = widget.leitnerDistribution?.newConceptsCount ?? 0;
    final newCardsLessonCap =
        LessonScenarioRegistry.configFor(LessonScenario.newCards).cardsToLearn;
    final newCardsLessonSize = newCardsCount < newCardsLessonCap
        ? newCardsCount
        : newCardsLessonCap;
    final learningCardsCount =
        LessonCountsSummary.learningCount(widget.leitnerDistribution);
    final practiceLessonCap = LessonScenarioRegistry.configFor(
      LessonScenario.practiceCards,
    ).cardsToLearn;
    final practiceLessonSize = learningCardsCount < practiceLessonCap
        ? learningCardsCount
        : practiceLessonCap;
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
    // Same rim + shadow as funnel / Leitner cards on this screen.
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
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            spreadRadius: 0.5,
            offset: const Offset(0, 5),
          ),
        ],
      );
    }

    final l10n = AppLocalizations.of(context)!;
    Widget buildButtonLabel({
      required IconData icon,
      required String title,
      required String subtitle,
      required int count,
      String? titleTimeSuffix,
      required Color? iconColor,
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
          Icon(icon, size: 20, color: iconColor),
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
                    const SizedBox(width: 6),
                    Text(count.toString(), style: countStyle),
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
      final backgroundColor = isEnabled
          ? Color.alphaBlend(
              tintColor.withValues(alpha: 0.38),
              colorScheme.surface,
            )
          : colorScheme.surfaceContainerHighest;
      final foregroundColor = isEnabled
          ? colorScheme.onSurface
          : colorScheme.onSurface.withValues(alpha: 0.45);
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: baseShape,
                backgroundColor: backgroundColor,
                foregroundColor: foregroundColor,
                disabledForegroundColor: foregroundColor,
                disabledBackgroundColor: backgroundColor,
                elevation: 0,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
              ),
              child: isStartingThisScenario
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(foregroundColor),
                      ),
                    )
                  : buildButtonLabel(
                      icon: icon,
                      title: label,
                      subtitle: subtitle,
                      count: scenarioCount,
                      titleTimeSuffix: titleTimeSuffix,
                      iconColor: foregroundColor,
                      foregroundColor: foregroundColor,
                    ),
            ),
          ),
        ),
      );
    }

    final combinedCard = RepaintBoundary(
      key: _tutorialCountersKey,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
            width: 1.0,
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
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Opacity(
                  opacity: 0.14,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Image.asset(
                      _learnHubBackgroundAsset,
                      width: double.infinity,
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isWideScreen ? 16.0 : 12.0,
                vertical: isWideScreen ? 14.0 : 12.0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        combinedCard,
        if (!widget.isOnline) ...[
          const SizedBox(height: 12),
          OfflineInlineHint(
            message: AppLocalizations.of(context)!.offlineReconnectToContinue,
          ),
        ],
      ],
    );
  }

  @override
  void initState() {
    super.initState();

    // Register callback to expose current settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onGetCurrentSettingsReady?.call(() {
        return {
          'cardsToLearn': 10,
          'cardMode': 'learned',
        };
      });
    });
  }

  @override
  void didUpdateWidget(covariant LessonStartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tutorialRunId != null &&
        oldWidget.tutorialRunId != widget.tutorialRunId &&
        oldWidget.tutorialRunId != null) {
      _startLearnTutorial();
    }
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showReadyToLearnHeader) ...[
            Row(
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.learnCardsPerBinTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (widget.isOnline && widget.onFilterPressed != null) ...[
                  const SizedBox(width: 10),
                  Align(
                    alignment: Alignment.center,
                    child: OutlinedButton.icon(
                      key: _tutorialFiltersKey,
                      onPressed: widget.onFilterPressed,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(
                          color: colorScheme.outline.withValues(alpha: 0.35),
                          width: 0.8,
                        ),
                        backgroundColor:
                            colorScheme.surface.withValues(alpha: 0.55),
                        foregroundColor:
                            colorScheme.onSurface.withValues(alpha: 0.82),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      icon: Icon(
                        Icons.filter_list,
                        size: 16,
                        color: colorScheme.onSurface.withValues(alpha: 0.8),
                      ),
                      label: Text(
                        l10n.filterFiltersTitle,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.info_outline,
                    size: 20,
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  onPressed: _startLearnTutorial,
                  style: IconButton.styleFrom(
                    padding: const EdgeInsets.all(4),
                    minimumSize: const Size(32, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  tooltip: AppLocalizations.of(context)!.learnHowToUseLearn,
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          // Responsive layout: Leitner, funnel counts (same numbers as filter sheet), filter/start
          Builder(
            builder: (context) {
              final screenWidth = MediaQuery.of(context).size.width;
              final isWideScreen = screenWidth >= 1024;

              // Keep the Leitner card footprint stable between placeholder and loaded states.
              // Match the real card's intrinsic footprint to avoid tiny overflows
              // while still keeping size fixed between loading and loaded states.
              const leitnerCardFixedHeight = 352.0;
              final showLeitnerPlaceholder = widget.leitnerDistribution == null;
              final leitnerCard = SizedBox(
                height: leitnerCardFixedHeight,
                child: widget.leitnerDistribution != null
                    ? LeitnerDistributionCard(
                        distribution: widget.leitnerDistribution!,
                        userId: widget.userId ?? 0,
                        onBinTap: widget.onLeitnerBinTap,
                      )
                    : showLeitnerPlaceholder
                        ? Container(
                            margin: const EdgeInsets.symmetric(horizontal: 0.0),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outline
                                    .withValues(alpha: 0.2),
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
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      16.0, 12.0, 16.0, 4.0),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Keep a fixed chart footprint while data loads.
                                      // Show a subtle loading cue without changing layout.
                                      SizedBox(
                                        height: 330,
                                        child: widget.isLoadingLeitner
                                            ? const Center(
                                                child: Opacity(
                                                  opacity: 0.35,
                                                  child: SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : const SizedBox.expand(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
              );

              if (isWideScreen) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: RepaintBoundary(
                        key: _tutorialLeitnerKey,
                        child: leitnerCard,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildFilterAndStartRow(context, isWideScreen: true),
                          if (widget.userId == null) ...[
                            const SizedBox(height: 16),
                            Center(
                              child: LoginPromptBanner(
                                message: AppLocalizations.of(context)!
                                    .learnLogInToSeeProgress,
                                onTap: widget.onNavigateToProfile,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              } else {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RepaintBoundary(
                      key: _tutorialLeitnerKey,
                      child: leitnerCard,
                    ),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 16),
          // Filter and Start Lesson row: below counters on wide screen (already in right column), here on narrow
          LayoutBuilder(
            builder: (context, constraints) {
              final isWideScreen = constraints.maxWidth >= 1024;
              if (isWideScreen) {
                return const SizedBox.shrink();
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildFilterAndStartRow(context, isWideScreen: false),
                  if (widget.userId == null) ...[
                    const SizedBox(height: 16),
                    Center(
                      child: LoginPromptBanner(
                        message: AppLocalizations.of(context)!
                            .learnLogInToSeeProgress,
                        onTap: widget.onNavigateToProfile,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
