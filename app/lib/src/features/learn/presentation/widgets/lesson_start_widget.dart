import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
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
  final String cardMode; // 'new' or 'learned'
  /// When false, hides the "Ready to learn" heading + in-widget info icon.
  /// The Learn hub can start the tutorial via a separate UI.
  final bool showReadyToLearnHeader;
  /// Monotonic run id used to trigger the tutorial overlay from outside.
  /// When changed, [_startLearnTutorial] will run.
  final int? tutorialRunId;
  final ValueChanged<int>? onCardsToLearnChanged;
  final VoidCallback? onFilterPressed;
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
    // When due cards exist: review (auto = due first). When none: lesson of new cards only.
    final effectiveCardMode = widget.dueCardsCount > 0 ? 'auto' : 'new';
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onStart = (widget.onGenerateAndStartLesson != null && widget.cardCount > 0)
        ? () async {
            await widget.onGenerateAndStartLesson!(10, effectiveCardMode);
          }
        : null;
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 14 : 16),
    );
    const baseShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
    );
    final Widget startLessonButton = isDark
        ? FilledButton.icon(
            onPressed: onStart,
            icon: Icon(
              Icons.play_arrow,
              size: isWideScreen ? 18 : 24,
            ),
            label: Text(
              widget.dueCardsCount > 0
                  ? AppLocalizations.of(context)!.learnStartReview
                  : AppLocalizations.of(context)!.learnStartLesson,
              style: labelStyle,
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, buttonHeight),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: baseShape,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
            ),
          )
        : ElevatedButton.icon(
            onPressed: onStart,
            icon: Icon(
              Icons.play_arrow,
              size: isWideScreen ? 18 : 24,
            ),
            label: Text(
              widget.dueCardsCount > 0
                  ? AppLocalizations.of(context)!.learnStartReview
                  : AppLocalizations.of(context)!.learnStartLesson,
              style: labelStyle,
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, buttonHeight),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: baseShape,
            ),
          );
    final Widget filterButton = isDark
        ? FilledButton(
            onPressed: widget.onFilterPressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size(buttonHeight, buttonHeight),
              padding: EdgeInsets.zero,
              shape: baseShape,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
            ),
            child: const Icon(Icons.filter_list, size: 20),
          )
        : ElevatedButton(
            onPressed: widget.onFilterPressed,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(buttonHeight, buttonHeight),
              padding: EdgeInsets.zero,
              shape: baseShape,
            ),
            child: const Icon(Icons.filter_list, size: 20),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.onFilterPressed != null) ...[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: RepaintBoundary(
              key: _tutorialFiltersKey,
              child: SizedBox(
                width: buttonHeight,
                height: buttonHeight,
                child: filterButton,
              ),
            ),
          ),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RepaintBoundary(
                key: _tutorialStartKey,
                child: SizedBox(
                  width: double.infinity,
                  height: buttonHeight,
                  child: startLessonButton,
                ),
              ),
              if (nextReviewText != null) nextReviewText,
            ],
          ),
        ),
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

                // Leitner distribution chart: show card immediately (data or loading placeholder)
                final showLeitnerPlaceholder = widget.leitnerDistribution == null &&
                    (widget.isLoadingLeitner || widget.userId != null);
                final leitnerCard = widget.leitnerDistribution != null
                    ? LeitnerDistributionCard(
                        distribution: widget.leitnerDistribution!,
                        languages: widget.languages,
                        userId: widget.userId ?? 0,
                        currentLearningLanguageCode: widget.learningLanguageCode,
                        onLearningLanguageChanged: widget.onLearningLanguageChanged,
                        isUpdatingLearningLanguage: widget.isUpdatingLearningLanguage,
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
                                  Row(
                                    children: [
                                      Text(
                                        '📚',
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          AppLocalizations.of(context)!.learnReviewBins,
                                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                      // Placeholder for refresh button
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  // Empty chart area with same height as actual chart
                                  SizedBox(
                                    height: 200,
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink();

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


