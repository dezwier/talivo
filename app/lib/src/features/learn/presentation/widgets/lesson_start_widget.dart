import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/domain/first_lesson.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_fill_column.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';

part 'lesson_start_widget_actions.dart';

const _learnHubBackgroundAsset = kLearnHubBackgroundAsset;

/// The bins chart fills what the screen leaves, within these heights.
const _leitnerChartMinHeight = 220.0;
const _leitnerChartMaxHeight = 520.0;
const _hubBottomGap = 24.0;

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

  final ValueChanged<int>? onCardsToLearnChanged;
  final VoidCallback? onFilterPressed;
  final ValueChanged<LeitnerBinData>? onLeitnerBinTap;
  final void Function(int cardsToLearn, String cardMode)? onSettingsChanged;
  final Future<void> Function(int cardsToLearn, String cardMode)?
      onGenerateAndStartLesson;
  final bool Function(LessonScenario scenario)? isLessonReady;
  final bool sessionStatsRefreshing;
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

  /// False while a lesson, its end card or another tab covers the hub.
  final bool isVisible;

  /// Shown above the hub, full width (the Learn tab's greeting).
  final Widget? header;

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
    this.tutorialRunId,
    this.onCardsToLearnChanged,
    this.onFilterPressed,
    this.onLeitnerBinTap,
    this.onSettingsChanged,
    this.onGenerateAndStartLesson,
    this.isLessonReady,
    this.sessionStatsRefreshing = false,
    this.onGetCurrentSettingsReady,
    this.leitnerDistribution,
    this.userId,
    this.onNavigateToProfile,
    this.onRefreshLeitner,
    this.isLoadingLeitner = false,
    this.intervalStartHours,
    this.onConfigUpdated,
    this.isOnline = true,
    this.isVisible = true,
    this.header,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  final _tutorialLeitnerKey = GlobalKey();
  final _tutorialFiltersKey = GlobalKey();
  final _tutorialStartKey = GlobalKey();
  final _tutorialPracticeKey = GlobalKey();
  final _tutorialDueKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  LessonScenario? _startingScenario;
  int _startScenarioRequestToken = 0;
  int? _firstLessonCheckedFor;
  int? _firstTipsCheckedFor;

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
    final includeFilter = widget.isOnline && widget.onFilterPressed != null;
    return TutorialStepConfig(
      hasIntro: false,
      messages: [
        l10n.learnTutorialDueButton,
        l10n.learnTutorialLearnBinButton,
        l10n.learnTutorialPracticeButton,
        l10n.learnTutorialBins,
        if (includeFilter) l10n.learnTutorialFilterButton,
      ],
      keys: [
        _tutorialDueKey,
        _tutorialStartKey,
        _tutorialPracticeKey,
        _tutorialLeitnerKey,
        if (includeFilter) _tutorialFiltersKey,
      ],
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
    _maybeStartFirstLesson();
    _maybeShowTipsAfterFirstLesson();
  }

  /// A new learner (only new cards) gets a lesson of new cards without a tap, once
  /// ([FirstLesson]); the hub shows after it.
  void _maybeStartFirstLesson() {
    final userId = widget.userId;
    if (userId == null || _firstLessonCheckedFor == userId) return;
    if (widget.onGenerateAndStartLesson == null ||
        !widget.isOnline ||
        widget.isLoadingLeitner ||
        widget.sessionStatsRefreshing ||
        _startingScenario != null ||
        !FirstLesson.isDue(widget.leitnerDistribution)) {
      return;
    }
    _firstLessonCheckedFor = userId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !await FirstLesson.claim(userId) || !mounted) return;
      if (widget.userId != userId || widget.onGenerateAndStartLesson == null) {
        return;
      }
      FirstLesson.markIntro();
      unawaited(_startScenario(LessonScenario.newCards));
    });
  }

  /// Back on the hub after that first lesson (its cards in the bins), the hub's tips run
  /// once ([FirstLesson.claimTips]).
  void _maybeShowTipsAfterFirstLesson() {
    final userId = widget.userId;
    if (userId == null || _firstTipsCheckedFor == userId) return;
    if (!widget.isVisible ||
        widget.isLoadingLeitner ||
        widget.sessionStatsRefreshing ||
        _startingScenario != null ||
        !FirstLesson.hasStarted(widget.leitnerDistribution)) {
      return;
    }
    _firstTipsCheckedFor = userId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !await FirstLesson.claimTips(userId) || !mounted) return;
      if (widget.userId == userId && widget.isVisible) _startLearnTutorial();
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
    _maybeStartFirstLesson();
    _maybeShowTipsAfterFirstLesson();
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    super.dispose();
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
      if (!widget.isOnline)
        _hubRow(
          OfflineInlineHint(message: l10n.offlineReconnectToContinue),
          top: 12,
        ),
      const SizedBox(height: _hubBottomGap),
    ];
    if (widget.isLoadingLeitner && widget.leitnerDistribution == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.header != null) widget.header!,
          _hubRow(const LearnHubLoadingPlaceholder(), top: 16),
          ...banners,
        ],
      );
    }
    final leitnerChart = SizedBox.expand(
      child: widget.leitnerDistribution != null
          ? LeitnerDistributionCard(
              distribution: widget.leitnerDistribution!,
              userId: widget.userId ?? 0,
              onBinTap: widget.onLeitnerBinTap,
              countsRefreshing: widget.sessionStatsRefreshing,
            )
          : null,
    );
    return _buildLearnHubBody(leitnerChart: leitnerChart, banners: banners);
  }
}
