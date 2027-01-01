import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/membership/data/free_pack_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/free_pack_builder.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_tour_keys.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';

part 'lesson_start_widget_actions.dart';


Widget _hubRow(Widget child, {double top = 0}) => Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, 0),
      child: child,
    );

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

  /// Monotonic run id used to trigger the tutorial overlay from outside.
  final int? tutorialRunId;

  final VoidCallback? onFilterPressed;

  /// A search or a filter (the topic decks aside) narrows the lessons: the filter button shows a dot.
  final bool filterActive;
  final ValueChanged<LeitnerBinData>? onLeitnerBinTap;
  final Future<void> Function(String cardMode)? onGenerateAndStartLesson;
  final bool Function(LessonScenario scenario)? isLessonReady;
  final bool sessionStatsRefreshing;
  final LeitnerDistribution? leitnerDistribution;
  final int? userId;
  final VoidCallback? onNavigateToProfile;
  final VoidCallback? onRefreshLeitner;
  final bool isLoadingLeitner;
  final int? intervalStartHours;
  final bool isOnline;

  /// The counts could not be loaded, also when the phone says it [isOnline]: what is kept on the
  /// device counts too. Always so without a connection.
  final bool usesKept;

  /// How many cards the lessons kept on the device for a card mode have: without a connection
  /// only those start. Null: nothing is kept.
  final int Function(String cardMode)? keptCards;

  /// The due cards left after the kept Review lessons done; null: as many as the bins say.
  final int? keptDueCards;

  /// Shown above the hub, full width (the Learn tab's greeting).
  final Widget? header;

  /// The hub's cards: words or sentences.
  final CardKind kind;

  const LessonStartWidget({
    super.key,
    required this.kind,
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
    required this.cardsToLearn,
    required this.cardMode,
    this.tutorialRunId,
    this.onFilterPressed,
    this.filterActive = false,
    this.onLeitnerBinTap,
    this.onGenerateAndStartLesson,
    this.isLessonReady,
    this.sessionStatsRefreshing = false,
    this.leitnerDistribution,
    this.userId,
    this.onNavigateToProfile,
    this.onRefreshLeitner,
    this.isLoadingLeitner = false,
    this.intervalStartHours,
    this.isOnline = true,
    this.usesKept = false,
    this.keptCards,
    this.keptDueCards,
    this.header,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  final _tutorialLeitnerKey = GlobalKey();
  final _tutorialFiltersKey = GlobalKey();
  late final _tutorialStartKey = LearnHubTourKeys.startLearning(widget.kind);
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
    final lessonReady = !widget.sessionStatsRefreshing &&
        (widget.isLessonReady?.call(scenario) ?? true);
    Timer? spinnerDelay;
    if (!lessonReady) {
      setState(() => _startingScenario = scenario);
    } else {
      spinnerDelay = Timer(const Duration(milliseconds: 120), () {
        if (!mounted || requestToken != _startScenarioRequestToken) return;
        setState(() => _startingScenario = scenario);
      });
    }
    try {
      await action();
    } finally {
      spinnerDelay?.cancel();
      if (mounted && requestToken == _startScenarioRequestToken) {
        setState(() => _startingScenario = null);
      }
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

  TutorialStepConfig _buildTutorialSteps() {
    final l10n = AppLocalizations.of(context)!;
    final includeFilter = widget.onFilterPressed != null;
    // A new learner's today card is Learn New alone: no Review or Practice to point at.
    bool shown(GlobalKey key) => key.currentContext != null;
    final steps = [
      if (shown(_tutorialDueKey)) (l10n.learnTutorialDueButton, _tutorialDueKey),
      (l10n.learnTutorialLearnBinButton, _tutorialStartKey),
      if (shown(_tutorialPracticeKey)) (l10n.learnTutorialPracticeButton, _tutorialPracticeKey),
      (l10n.learnTutorialBins, _tutorialLeitnerKey),
      if (includeFilter) (l10n.learnTutorialFilterButton, _tutorialFiltersKey),
    ];
    return TutorialStepConfig(
      hasIntro: false,
      messages: [for (final (message, _) in steps) message],
      keys: [for (final (_, key) in steps) key],
    );
  }

  void _insertTutorialOverlay(TutorialStepConfig config) {
    _removeTutorialOverlay();
    if (config.messages.isEmpty) return;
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

  Future<void> _ensureTutorialTargetVisible(GlobalKey key) async {
    final target = key.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 220),
      alignment: 0.12,
      curve: Curves.easeOutCubic,
    );
  }

  void _showTutorialStep() {
    final config = _buildTutorialSteps();
    if (config.messages.isEmpty) return;
    _tutorialStep = _tutorialStep.clamp(0, config.stepCount - 1);
    _insertTutorialOverlay(config);

    final highlightIndex = config.hasIntro ? _tutorialStep - 1 : _tutorialStep;
    if (highlightIndex < 0 || highlightIndex >= config.keys.length) return;
    final key = config.keys[highlightIndex];
    final step = _tutorialStep;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _ensureTutorialTargetVisible(key);
      if (!mounted || _tutorialStep != step) return;
      _insertTutorialOverlay(config);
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

  /// The greeting, with a note under it while there is no connection.
  Widget? _header() {
    if (widget.isOnline) return widget.header;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.header != null) widget.header!,
        _hubRow(
          Text(
            AppLocalizations.of(context)!.offlineNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
          top: 8,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final banners = <Widget>[
      if (widget.userId == null)
        _hubRow(
          Center(
            child: LoginPromptBanner(
              message: l10n.learnLogInToSeeProgress,
              onTap: widget.onNavigateToProfile,
            ),
          ),
          top: 16,
        ),
      const SizedBox(height: LearnHubLayout.bottomGap),
    ];
    if (widget.isLoadingLeitner && widget.leitnerDistribution == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_header() case final header?) header,
          _hubRow(const LearnHubLoadingPlaceholder(), top: 16),
          ...banners,
        ],
      );
    }
    final distribution = widget.leitnerDistribution;
    final leitnerChart = distribution != null
        ? LeitnerDistributionCard(
            distribution: distribution,
            userId: widget.userId ?? 0,
            onBinTap: widget.onLeitnerBinTap,
            countsRefreshing: widget.sessionStatsRefreshing,
          )
        : const SizedBox.shrink();
    return _buildLearnHubBody(leitnerChart: leitnerChart, banners: banners);
  }
}
