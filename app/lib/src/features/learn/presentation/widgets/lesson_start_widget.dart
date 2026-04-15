import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';

/// Widget that displays a start screen for the lesson
class LessonStartWidget extends StatefulWidget {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;
  final int cardsToLearn;
  final String cardMode; // 'new', 'learned', or 'auto'
  /// When true, shows the "Ready to learn" heading + info icon above the Leitner chart.
  final bool showReadyToLearnHeader;
  /// Monotonic run id used to trigger the tutorial overlay from outside.
  final int? tutorialRunId;
  final ValueChanged<int>? onCardsToLearnChanged;
  final VoidCallback? onFilterPressed;
  /// Opens the language features catalog end drawer.
  final VoidCallback? onGrammarPressed;
  final void Function(int cardsToLearn, String cardMode)? onSettingsChanged;
  final Future<void> Function(int cardsToLearn, String cardMode)? onGenerateAndStartLesson;
  final void Function(Map<String, dynamic> Function() getCurrentSettings)? onGetCurrentSettingsReady;
  final LeitnerDistribution? leitnerDistribution;
  final List<Language> languages;
  final int? userId;
  final VoidCallback? onNavigateToProfile;
  final VoidCallback? onRefreshLeitner;
  final bool isLoadingLeitner;
  final int? intervalStartHours;
  final VoidCallback? onConfigUpdated;
  final String? learningLanguageCode;
  final ValueChanged<String?>? onLearningLanguageChanged;
  final bool isUpdatingLearningLanguage;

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
    this.onGrammarPressed,
    this.onSettingsChanged,
    this.onGenerateAndStartLesson,
    this.onGetCurrentSettingsReady,
    this.leitnerDistribution,
    this.languages = const [],
    this.userId,
    this.onNavigateToProfile,
    this.onRefreshLeitner,
    this.isLoadingLeitner = false,
    this.intervalStartHours,
    this.onConfigUpdated,
    this.learningLanguageCode,
    this.onLearningLanguageChanged,
    this.isUpdatingLearningLanguage = false,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  final _tutorialLeitnerKey = GlobalKey();
  final _tutorialCountersKey = GlobalKey();
  final _tutorialFiltersKey = GlobalKey();
  final _tutorialStartKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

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
    final config = TutorialStepConfig(
      messages: const [
        'Use this area to track your Leitner bins, review your progress, and start your next lesson.'
      ],
      keys: const [],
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

  Widget _buildFilterAndStartRow(BuildContext context, {required bool isWideScreen}) {
    const buttonHeight = 48.0;
    final newCardsCount = widget.leitnerDistribution?.newConceptsCount ?? 0;
    final learningCardsCount =
        LessonCountsSummary.learningCount(widget.leitnerDistribution);
    final activeScenario = LessonScenarioRegistry.resolveForStart(
      dueCardsCount: widget.dueCardsCount,
      newCardsCount: newCardsCount,
      learningCardsCount: learningCardsCount,
    );
    final activeScenarioConfig =
        LessonScenarioRegistry.configFor(activeScenario);
    final effectiveCardMode = activeScenarioConfig.startCardMode;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onStart = (widget.onGenerateAndStartLesson != null && widget.cardCount > 0)
        ? () async {
            await widget.onGenerateAndStartLesson!(
              activeScenarioConfig.cardsToLearn,
              effectiveCardMode,
            );
          }
        : null;
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 14 : 16),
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
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    // Dark: filled primary. Light: default Elevated look is a light surface + dark text,
    // not a solid primary block (primary is a dark grey in this app).
    final learnShellFill =
        isDark ? colorScheme.primary : colorScheme.primaryContainer;
    final learnForeground =
        isDark ? colorScheme.onPrimary : colorScheme.onSurface;
    final learnButtonLabel = activeScenario == LessonScenario.reviewCards
        ? AppLocalizations.of(context)!.learnStartReview
        : AppLocalizations.of(context)!.learnStartLesson;

    final grammarFill = colorScheme.surfaceContainerHighest;
    final grammarOnFill = colorScheme.onSurface;
    // Light theme only: swap the two buttons' fills/foregrounds (dark keeps Learn primary, language features muted).
    final Color learnShellFillResolved;
    final Color learnForegroundResolved;
    final Color grammarShellFillResolved;
    final Color grammarForegroundResolved;
    if (isDark) {
      learnShellFillResolved = learnShellFill;
      learnForegroundResolved = learnForeground;
      grammarShellFillResolved = grammarFill;
      grammarForegroundResolved = grammarOnFill;
    } else {
      learnShellFillResolved = grammarFill;
      learnForegroundResolved = grammarOnFill;
      grammarShellFillResolved = learnShellFill;
      grammarForegroundResolved = learnForeground;
    }

    Widget buildButtonLabel({
      required IconData icon,
      required String text,
      required Color? iconColor,
    }) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 8),
          Text(text, style: labelStyle),
        ],
      );
    }

    final Widget startLessonButton = Container(
      width: double.infinity,
      height: buttonHeight,
      decoration: learnHubButtonShell(learnShellFillResolved),
      child: isDark
          ? FilledButton(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, buttonHeight),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: baseShape,
                backgroundColor: Colors.transparent,
                foregroundColor: learnForegroundResolved,
                surfaceTintColor: Colors.transparent,
              ),
              child: buildButtonLabel(
                icon: Icons.school_rounded,
                text: learnButtonLabel,
                iconColor: learnForegroundResolved,
              ),
            )
          : ElevatedButton(
              onPressed: onStart,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, buttonHeight),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: baseShape,
                backgroundColor: Colors.transparent,
                foregroundColor: learnForegroundResolved,
                elevation: 0,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
              ),
              child: buildButtonLabel(
                icon: Icons.school_rounded,
                text: learnButtonLabel,
                iconColor: learnForegroundResolved,
              ),
            ),
    );
    final firstNextAt = widget.leitnerDistribution?.firstNextReviewAt;
    final showNextReview = firstNextAt != null && firstNextAt.isAfter(DateTime.now());
    final nextReviewText = showNextReview
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: Text(
                AppLocalizations.of(context)!.learnNextReviewAt(_formatFirstNextReview(firstNextAt)),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          )
        : null;
    final l10n = AppLocalizations.of(context)!;
    final grammarButton = widget.onGrammarPressed != null
        ? Container(
            width: double.infinity,
            height: buttonHeight,
            decoration: learnHubButtonShell(grammarShellFillResolved),
            child: isDark
                ? FilledButton(
                    onPressed: widget.onGrammarPressed,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, buttonHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: baseShape,
                      backgroundColor: Colors.transparent,
                      foregroundColor: grammarForegroundResolved,
                      surfaceTintColor: Colors.transparent,
                    ),
                    child: buildButtonLabel(
                      icon: Icons.menu_book_rounded,
                      text: l10n.lemmaActionGrammarLabel,
                      iconColor: grammarForegroundResolved,
                    ),
                  )
                : ElevatedButton(
                    onPressed: widget.onGrammarPressed,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, buttonHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: baseShape,
                      backgroundColor: Colors.transparent,
                      foregroundColor: grammarForegroundResolved,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                    ),
                    child: buildButtonLabel(
                      icon: Icons.menu_book_rounded,
                      text: l10n.lemmaActionGrammarLabel,
                      iconColor: grammarForegroundResolved,
                    ),
                  ),
          )
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          key: _tutorialStartKey,
          child: startLessonButton,
        ),
        if (grammarButton != null) const SizedBox(height: 16),
        if (grammarButton != null) grammarButton,
        if (nextReviewText != null) nextReviewText,
      ],
    );
  }

  /// Formats the "first next review" time for small print below the start button.
  static String _formatFirstNextReview(DateTime? date) {
    if (date == null) return 'No upcoming review';
    final now = DateTime.now();
    final difference = date.difference(now);
    if (difference.isNegative) return 'Now';
    if (difference.inMinutes == 0) return 'in 1m';
    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        return 'in ${difference.inMinutes}m';
      }
      final hours = difference.inHours;
      final minutes = difference.inMinutes.remainder(60);
      if (minutes == 0) return 'in ${hours}h';
      return 'in ${hours}h ${minutes}m';
    } else if (difference.inDays == 1) {
      return 'Tomorrow';
    } else if (difference.inDays < 7) {
      return 'in ${difference.inDays}d';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return weeks == 1 ? 'in 1 week' : 'in $weeks weeks';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 30).floor();
      return months == 1 ? 'in 1 month' : 'in $months months';
    } else {
      final years = (difference.inDays / 365).floor();
      return years == 1 ? 'in 1 year' : 'in $years years';
    }
  }

  @override
  void initState() {
    super.initState();

    // Register callback to expose current settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onGetCurrentSettingsReady?.call(() {
        return {
          'cardsToLearn': 10,
          'cardMode': 'auto', // Auto mode - will be handled by controller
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
                  AppLocalizations.of(context)!.learnReadyToLearn,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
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

                final funnelCard = RepaintBoundary(
                  key: _tutorialCountersKey,
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 0.0),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                        width: 1.0,
                        style: BorderStyle.solid,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 6.0),
                          LessonCountsSummary(
                            conceptsWithBothLanguagesCount:
                                widget.conceptsWithBothLanguagesCount,
                            dueCardsCount: widget.dueCardsCount,
                            leitnerDistribution: widget.leitnerDistribution,
                          ),
                          const SizedBox(height: 6.0),
                        ],
                      ),
                    ),
                  ),
                );

                // Keep the Leitner card footprint stable between placeholder and loaded states.
                // Match the real card's intrinsic footprint to avoid tiny overflows
                // while still keeping size fixed between loading and loaded states.
                const leitnerCardFixedHeight = 256.0;
                final showLeitnerPlaceholder = widget.leitnerDistribution == null;
                final leitnerCard = SizedBox(
                  height: leitnerCardFixedHeight,
                  child: widget.leitnerDistribution != null
                      ? LeitnerDistributionCard(
                          distribution: widget.leitnerDistribution!,
                          languages: widget.languages,
                          userId: widget.userId ?? 0,
                          currentLearningLanguageCode: widget.learningLanguageCode,
                          onLearningLanguageChanged: widget.onLearningLanguageChanged,
                          isUpdatingLearningLanguage: widget.isUpdatingLearningLanguage,
                          onFilterPressed: widget.onFilterPressed,
                          filterKey: _tutorialFiltersKey,
                        )
                      : showLeitnerPlaceholder
                          ? Container(
                            margin: const EdgeInsets.symmetric(horizontal: 0.0),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      height: 30,
                                      child: Row(
                                    children: [
                                      const Spacer(),
                                      if (widget.onFilterPressed != null) ...[
                                        Icon(
                                          Icons.filter_list,
                                          size: 15,
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                        Icon(
                                          Icons.zoom_in_map,
                                          size: 15,
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
                                        ),
                                      ],
                                    ),
                                    ),
                                    const SizedBox(height: 8),
                                    // Keep a fixed chart footprint while data loads.
                                    // Intentionally no spinner to avoid visual jitter.
                                    SizedBox(
                                      height: 200,
                                      child: const SizedBox.expand(),
                                    ),
                                  ],
                                ),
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
                            funnelCard,
                            const SizedBox(height: 16),
                            _buildFilterAndStartRow(context, isWideScreen: true),
                            if (widget.userId == null) ...[
                              const SizedBox(height: 16),
                              Center(
                                child: LoginPromptBanner(
                                  message: AppLocalizations.of(context)!.learnLogInToSeeProgress,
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
                      const SizedBox(height: 16),
                      funnelCard,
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
                          message: AppLocalizations.of(context)!.learnLogInToSeeProgress,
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


