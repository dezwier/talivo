import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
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

  @override
  void initState() {
    super.initState();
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

  Widget _buildMetaLine(
    BuildContext context, {
    required String exerciseTypeName,
    required int currentCard,
    required int totalCards,
  }) {
    final cleanedExerciseTypeName =
        exerciseTypeName.replaceFirst(RegExp(r'^\d+\.\d+\s+'), '');
    final baseStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
          fontSize: AppTypography.scaleFontSize(12),
          fontWeight: FontWeight.w500,
        );
    final lessonLabel = widget.lessonScenarioLabel?.trim();
    final leftPart = (lessonLabel != null && lessonLabel.isNotEmpty)
        ? '$lessonLabel · $cleanedExerciseTypeName'
        : cleanedExerciseTypeName;
    final suffix = ' ($currentCard/$totalCards)';
    final iconData = _resolveScenarioIcon(widget.lessonScenario);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconData != null) ...[
          Icon(
            iconData,
            size: AppTypography.scaleFontSize(13),
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(width: 6),
        ],
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: leftPart, style: baseStyle),
              TextSpan(text: suffix, style: baseStyle),
            ],
          ),
          textAlign: TextAlign.center,
        ),
      ],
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
        return false;
      case ExerciseType.discovery:
      case ExerciseType.summary:
      case ExerciseType.matchImageAudio:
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
    final metaPaddingBottom =
        currentExercise.type == ExerciseType.discovery ? 8.0 : 8.0;

    final isPracticeLesson =
        widget.lessonScenario == LessonScenario.practiceCards;
    final usesSharedNextButton = _usesSharedNextButton(currentExercise.type);
    final showSharedNextButton = usesSharedNextButton &&
        (!_isMatchImageAudioExercise(currentExercise.type) ||
            _matchImageAudioCanSubmit);

    return Stack(
      children: [
        Column(
          children: [
            // Exercise Content
            Expanded(
              child: RepaintBoundary(
                child: Column(
                  children: [
                    Padding(
                      padding:
                          EdgeInsets.fromLTRB(16, 25, 16, metaPaddingBottom),
                      child: _buildMetaLine(
                        context,
                        exerciseTypeName: currentExercise.type.displayName,
                        currentCard: widget.currentIndex + 1,
                        totalCards: totalExercises,
                      ),
                    ),
                    Expanded(
                      child: ExerciseWidget(
                        key: ValueKey('exercise_${currentExercise.id}'),
                        exercise: currentExercise,
                        nativeLanguage: widget.nativeLanguage,
                        learningLanguage: widget.learningLanguage,
                        autoPlay: shouldAutoPlayThisBuild,
                        onComplete: _handleExerciseComplete,
                        matchImageAudioKey:
                            currentExercise.type == ExerciseType.matchImageAudio
                                ? _matchImageAudioKey
                                : null,
                        onExerciseStart: widget.onExerciseStart,
                        onExerciseComplete: widget.onExerciseComplete,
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
        // Back arrow button in upper left corner of screen
        Positioned(
          left: 0,
          top: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: IconButton(
                onPressed: isFirstExercise ? null : _handlePrevious,
                icon: Icon(
                  Icons.arrow_back,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurface.withValues(
                        alpha: isFirstExercise ? 0.2 : 0.4,
                      ),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                tooltip: 'Previous',
              ),
            ),
          ),
        ),
        // Dismiss button in upper right corner of screen
        if (widget.onDismiss != null)
          Positioned(
            right: 0,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: IconButton(
                  onPressed: widget.onDismiss,
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.4),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Dismiss lesson',
                ),
              ),
            ),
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
        if (isPracticeLesson)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: ExerciseNextButton(
                onPressed: widget.onFinish,
                label: AppLocalizations.of(context)!.learnFinishLesson,
                icon: Icons.flag_rounded,
              ),
            ),
          ),
      ],
    );
  }
}
