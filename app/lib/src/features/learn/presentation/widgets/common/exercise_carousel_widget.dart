import 'package:flutter/material.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_header.dart';
import 'package:archipelago/src/features/shared/data/answer_streak.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Widget that displays a carousel of exercises
class ExerciseCarouselWidget extends StatefulWidget {
  final List<Exercise> exercises;
  final int currentIndex;
  final String? nativeLanguage;
  final String? learningLanguage;
  final LessonScenario? lessonScenario;
  final String? lessonScenarioLabel;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onFinish;
  final VoidCallback? onDismiss;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onDiscoveryAudioBackfilled;
  final Future<void> Function({
    required int conceptId,
    required String imageUrl,
  })? onDiscoveryImageBackfilled;

  const ExerciseCarouselWidget({
    super.key,
    required this.exercises,
    required this.currentIndex,
    this.nativeLanguage,
    this.learningLanguage,
    this.lessonScenario,
    this.lessonScenarioLabel,
    this.onPrevious,
    this.onNext,
    this.onFinish,
    this.onDismiss,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onDiscoveryAudioBackfilled,
    this.onDiscoveryImageBackfilled,
  });

  @override
  State<ExerciseCarouselWidget> createState() => _ExerciseCarouselWidgetState();
}

class _ExerciseCarouselWidgetState extends State<ExerciseCarouselWidget> {
  bool _shouldAutoPlay = false;
  int? _lastAutoPlayedIndex;
  final GlobalKey _matchImageAudioKey = GlobalKey();
  bool _autoPlayCallbackScheduled = false;
  bool _matchImageAudioCanSubmit = false;

  /// The match or scaffold on screen is answered right: Next shows for it.
  bool _answeredRight = false;

  /// The outcome of each exercise answered in this lesson, by index: the first one given (a
  /// symbol's is the one that stands, as Mark as correct changes its answer).
  final Map<int, ExerciseOutcome> _outcomes = {};

  /// Right answers in a row, on from the lessons before this one ([AnswerStreak]).
  int _streak = 0;

  @override
  void initState() {
    super.initState();
    _startStreak();
    // Autoplay the first exercise when lesson starts
    if (widget.currentIndex == 0) {
      _shouldAutoPlay = true;
      _lastAutoPlayedIndex = 0;
      _autoPlayCallbackScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _autoPlayCallbackScheduled = false;
          setState(() {
            _shouldAutoPlay = false;
          });
        }
      });
    }
  }

  @override
  void didUpdateWidget(ExerciseCarouselWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex ||
        widget.exercises.length != oldWidget.exercises.length) {
      _matchImageAudioCanSubmit = false;
      _answeredRight = false;
    }
    if (_isOtherLesson(oldWidget.exercises)) {
      _outcomes.clear();
      _startStreak();
    }
    // Check if we navigated forward (to next exercise)
    if (widget.currentIndex > oldWidget.currentIndex &&
        oldWidget.currentIndex >= 0) {
      if (_lastAutoPlayedIndex != widget.currentIndex) {
        _shouldAutoPlay = true;
        _lastAutoPlayedIndex = widget.currentIndex;
        // Schedule callback only if not already scheduled
        if (!_autoPlayCallbackScheduled) {
          _autoPlayCallbackScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _autoPlayCallbackScheduled = false;
              setState(() {
                _shouldAutoPlay = false;
              });
            }
          });
        }
      } else {
        _shouldAutoPlay = false;
      }
    } else {
      _shouldAutoPlay = false;
    }
  }

  /// Whether [old] is another lesson's exercises than this one's.
  bool _isOtherLesson(List<Exercise> old) {
    final now = widget.exercises;
    if (now.length != old.length) return true;
    return now.isNotEmpty && now.first.id != old.first.id;
  }

  /// Whether an exercise of [type] asks something: a card that is only read (a discovery, a
  /// summary) neither adds to the streak nor ends it.
  static bool _isAnswer(ExerciseType type) => !const {
        ExerciseType.discovery,
        ExerciseType.summary,
        ExerciseType.theoryDiscovery,
        ExerciseType.symbolDiscovery,
        ExerciseType.symbolSummary,
      }.contains(type);

  /// A lesson starts: its streak goes on from the last lesson's, read from the API when the
  /// app does not know it yet.
  void _startStreak() {
    AnswerStreak.start();
    _streak = AnswerStreak.base;
    AnswerStreak.load().then((changed) {
      if (changed && mounted) setState(_countStreak);
    });
  }

  void _countStreak() {
    final answered = _outcomes.keys.toList()..sort();
    _streak = AnswerStreak.through(
        [for (final i in answered) _outcomes[i] == ExerciseOutcome.succeeded]);
  }

  void _onExerciseComplete(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason}) {
    if (_isAnswer(exercise.type)) {
      if (exercise.type.isSymbol) {
        _outcomes[widget.currentIndex] = outcome;
      } else {
        _outcomes.putIfAbsent(widget.currentIndex, () => outcome);
      }
      final before = _streak;
      _countStreak();
      if (_streak != before && mounted) setState(() {});
    }
    widget.onExerciseComplete?.call(exercise, outcome,
        hintCount: hintCount, failureReason: failureReason);
  }

  bool get isFirstExercise => widget.currentIndex == 0;
  bool get isLastExercise => widget.currentIndex >= widget.exercises.length - 1;
  int get totalExercises => widget.exercises.length;

  void _handleExerciseComplete() {
    // Move to next exercise when exercise completes
    if (widget.currentIndex < widget.exercises.length - 1) {
      if (widget.onNext != null) {
        widget.onNext!();
      }
    } else {
      // Last exercise, finish lesson
      if (widget.onFinish != null) {
        widget.onFinish!();
      }
    }
  }

  void _handleNext() {
    final currentExercise = widget.exercises[widget.currentIndex];

    // A theory card's discovery is recorded (a word's is not): it was read once Next is tapped.
    if (currentExercise.type == ExerciseType.theoryDiscovery ||
        currentExercise.type == ExerciseType.symbolDiscovery) {
      widget.onExerciseComplete
          ?.call(currentExercise, ExerciseOutcome.succeeded);
    }

    // For matchImageAudio exercises, check answer first if not checked
    if (currentExercise.type == ExerciseType.matchImageAudio) {
      final state = _matchImageAudioKey.currentState;
      if (state != null) {
        // Use dynamic to call the method (state is _MatchImageInfoExerciseWidgetState)
        try {
          final result = (state as dynamic).checkAnswerIfNeeded();
          if (result == true) {
            // Answer was checked, don't proceed yet (will proceed after feedback)
            return;
          }
        } catch (e) {
          // Method doesn't exist or error, proceed normally
        }
      }
    }

    // Move to next exercise
    if (widget.currentIndex < widget.exercises.length - 1) {
      if (widget.onNext != null) {
        widget.onNext!();
      }
    } else {
      // Last exercise, finish lesson
      if (widget.onFinish != null) {
        widget.onFinish!();
      }
    }
  }

  void _handlePrevious() {
    if (widget.currentIndex > 0) {
      // Go to previous exercise
      if (widget.onPrevious != null) {
        widget.onPrevious!();
      }
    }
  }

  Widget _buildLessonInfoLine(
    BuildContext context, {
    required String exerciseTypeName,
    required int currentCard,
    required int totalCards,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cleanedExerciseTypeName =
        exerciseTypeName.replaceFirst(RegExp(r'^\d+\.\d+\s+'), '');
    final subtleForeground = colorScheme.onSurface.withValues(alpha: 0.3);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: subtleForeground,
      fontSize: AppTypography.scaleFontSize(12),
      fontWeight: FontWeight.w500,
      height: 1.1,
    );
    final lessonLabel = widget.lessonScenarioLabel?.trim();
    final leftPart = (lessonLabel != null && lessonLabel.isNotEmpty)
        ? '$lessonLabel · $cleanedExerciseTypeName'
        : cleanedExerciseTypeName;
    final suffix = ' ($currentCard/$totalCards)';
    final iconData = _resolveScenarioIcon(widget.lessonScenario);

    return SizedBox(
      height: CircularHeaderActionButton.size,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconData != null) ...[
              Icon(
                iconData,
                size: AppTypography.scaleFontSize(13),
                color: subtleForeground,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              fit: FlexFit.loose,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: leftPart, style: labelStyle),
                    TextSpan(text: suffix, style: labelStyle),
                  ],
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: QuestionStreakBadge(streak: _streak, compact: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderActionButton({
    required IconData icon,
    required VoidCallback? onPressed,
    required String tooltip,
    bool muted = false,
  }) {
    return CircularHeaderActionButton(
      icon: icon,
      onPressed: onPressed,
      tooltip: tooltip,
      muted: muted,
    );
  }

  Widget _buildBackButton(BuildContext context) {
    return _buildHeaderActionButton(
      icon: Icons.arrow_back_rounded,
      onPressed: isFirstExercise ? null : _handlePrevious,
      tooltip: 'Previous',
      muted: isFirstExercise,
    );
  }

  Widget _buildDismissButton(BuildContext context) {
    return _buildHeaderActionButton(
      icon: Icons.close_rounded,
      onPressed: widget.onDismiss,
      tooltip: 'Dismiss lesson',
    );
  }

  IconData? _resolveScenarioIcon(LessonScenario? scenario) {
    switch (scenario) {
      case LessonScenario.reviewCards:
        return Icons.history;
      case LessonScenario.newCards:
        return Icons.auto_awesome;
      case LessonScenario.practiceCards:
        return Icons.fitness_center;
      case null:
        return null;
    }
  }

  Widget _buildLessonHeaderRow(
    BuildContext context, {
    required String exerciseTypeName,
    required int currentCard,
    required int totalCards,
    required double bottomPadding,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, bottomPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildBackButton(context),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: _buildLessonInfoLine(
                      context,
                      exerciseTypeName: exerciseTypeName,
                      currentCard: currentCard,
                      totalCards: totalCards,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          if (widget.onDismiss != null)
            _buildDismissButton(context)
          else
            const SizedBox(width: CircularHeaderActionButton.size),
        ],
      ),
    );
  }

  /// The header's name of [type]: a theory exercise in the app's language.
  static String _exerciseName(BuildContext context, ExerciseType type) =>
      switch (type) {
        ExerciseType.theoryDiscovery =>
          AppLocalizations.of(context)!.learnTheoryCardExercise,
        ExerciseType.theoryQuestion =>
          AppLocalizations.of(context)!.learnTheoryQuestionExercise,
        ExerciseType.symbolDiscovery =>
          AppLocalizations.of(context)!.symbolDiscoveryExercise,
        ExerciseType.symbolSummary =>
          AppLocalizations.of(context)!.symbolSummaryExercise,
        ExerciseType.symbolMatch =>
          AppLocalizations.of(context)!.symbolMatchExercise,
        ExerciseType.symbolTrace =>
          AppLocalizations.of(context)!.symbolTraceExercise,
        ExerciseType.symbolDraw =>
          AppLocalizations.of(context)!.symbolDrawExercise,
        _ => type.displayName,
      };

  static bool _isMatchImageAudioExercise(ExerciseType type) =>
      type == ExerciseType.matchImageAudio;

  static bool _usesSharedNextButton(ExerciseType type) {
    switch (type) {
      case ExerciseType.matchImageInfo:
      case ExerciseType.matchInfoImage:
      case ExerciseType.matchAudioImage:
      case ExerciseType.matchDescriptionPhrase:
      case ExerciseType.matchPhraseDescription:
      case ExerciseType.scaffoldFromImage:
      case ExerciseType.closeExercise:
      case ExerciseType.closeFreeExercise:
      case ExerciseType.swipeExercise:
      case ExerciseType.theoryQuestion:
      case ExerciseType.symbolMatch:
      case ExerciseType.symbolTrace:
      case ExerciseType.symbolDraw:
        return false;
      case ExerciseType.discovery:
      case ExerciseType.summary:
      case ExerciseType.matchImageAudio:
      case ExerciseType.theoryDiscovery:
      case ExerciseType.symbolDiscovery:
      case ExerciseType.symbolSummary:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shouldAutoPlayThisBuild = _shouldAutoPlay;

    if (widget.exercises.isEmpty) {
      return const Center(
        child: Text('No exercises available'),
      );
    }

    if (widget.currentIndex < 0 ||
        widget.currentIndex >= widget.exercises.length) {
      return const Center(
        child: Text('Invalid exercise index'),
      );
    }

    final currentExercise = widget.exercises[widget.currentIndex];
    final exerciseWidgetKey = currentExercise.type == ExerciseType.swipeExercise
        ? const ValueKey<String>('exercise_swipe_stable')
        : ValueKey<String>('exercise_${currentExercise.id}');
    const metaPaddingBottom = 0.0;

    final usesSharedNextButton = _usesSharedNextButton(currentExercise.type);
    final showSharedNextButton = _answeredRight ||
        (usesSharedNextButton &&
            (!_isMatchImageAudioExercise(currentExercise.type) ||
                _matchImageAudioCanSubmit));

    return Stack(
      children: [
        Column(
          children: [
            // Exercise Content
            Expanded(
              child: RepaintBoundary(
                child: Column(
                  children: [
                    _buildLessonHeaderRow(
                      context,
                      exerciseTypeName:
                          _exerciseName(context, currentExercise.type),
                      currentCard: widget.currentIndex + 1,
                      totalCards: totalExercises,
                      bottomPadding: metaPaddingBottom,
                    ),
                    Expanded(
                      child: ExerciseWidget(
                        key: exerciseWidgetKey,
                        exercise: currentExercise,
                        nativeLanguage: widget.nativeLanguage,
                        learningLanguage: widget.learningLanguage,
                        autoPlay: shouldAutoPlayThisBuild,
                        onComplete: _handleExerciseComplete,
                        onAnswered: () {
                          if (!_answeredRight) {
                            setState(() => _answeredRight = true);
                          }
                        },
                        matchImageAudioKey:
                            currentExercise.type == ExerciseType.matchImageAudio
                                ? _matchImageAudioKey
                                : null,
                        onExerciseStart: widget.onExerciseStart,
                        onExerciseComplete: widget.onExerciseComplete == null
                            ? null
                            : _onExerciseComplete,
                        onDiscoveryAudioBackfilled:
                            widget.onDiscoveryAudioBackfilled,
                        onDiscoveryImageBackfilled:
                            widget.onDiscoveryImageBackfilled,
                        onMatchImageAudioCanSubmitChanged: (canSubmit) {
                          if (_matchImageAudioCanSubmit == canSubmit) return;
                          setState(() => _matchImageAudioCanSubmit = canSubmit);
                        },
                        lessonScenario: widget.lessonScenario,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        // Shared Next/Finish button (hidden for self-managed exercise flows).
        if (showSharedNextButton)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: ExerciseNextButton(
                onPressed: _handleNext,
                label: isLastExercise ? 'Finish' : 'Next',
                icon: isLastExercise ? Icons.check : Icons.arrow_forward,
              ),
            ),
          ),
      ],
    );
  }
}
