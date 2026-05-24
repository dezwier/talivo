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
    final subtleForeground =
        colorScheme.onSurface.withValues(alpha: 0.3);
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
      height: _headerBarHeight,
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
          ],
        ),
      ),
    );
  }

  static const double _headerBarHeight = 30;
  static const double _headerActionIconSize = 18;

  Widget _buildHeaderActionButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback? onPressed,
    required String tooltip,
    bool muted = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = colorScheme.onSurface.withValues(
      alpha: muted ? 0.24 : 0.78,
    );

    return Tooltip(
      message: tooltip,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.surfaceContainerHigh,
          foregroundColor: foreground,
          disabledBackgroundColor:
              colorScheme.surfaceContainerHigh.withValues(alpha: 0.55),
          disabledForegroundColor: foreground,
          elevation: 0,
          visualDensity: VisualDensity.standard,
          padding: EdgeInsets.zero,
          minimumSize: const Size(_headerBarHeight, _headerBarHeight),
          maximumSize: const Size(_headerBarHeight, _headerBarHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_headerBarHeight / 2),
          ),
        ),
        child: Icon(icon, size: _headerActionIconSize),
      ),
    );
  }

  Widget _buildBackButton(BuildContext context) {
    return _buildHeaderActionButton(
      context,
      icon: Icons.arrow_back_rounded,
      onPressed: isFirstExercise ? null : _handlePrevious,
      tooltip: 'Previous',
      muted: isFirstExercise,
    );
  }

  Widget _buildDismissButton(BuildContext context) {
    return _buildHeaderActionButton(
      context,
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
            const SizedBox(width: _headerBarHeight),
        ],
      ),
    );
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
    final exerciseWidgetKey = currentExercise.type == ExerciseType.swipeExercise
        ? const ValueKey<String>('exercise_swipe_stable')
        : ValueKey<String>('exercise_${currentExercise.id}');
    const metaPaddingBottom = 0.0;

    final isPracticeLesson =
        widget.lessonScenario == LessonScenario.practiceCards;
    final isSwipeExercise =
        currentExercise.type == ExerciseType.swipeExercise;
    final usesSharedNextButton = _usesSharedNextButton(currentExercise.type);
    final showSharedNextButton = usesSharedNextButton &&
        (!_isMatchImageAudioExercise(currentExercise.type) ||
            _matchImageAudioCanSubmit);
    final showPracticeFinishButton = isPracticeLesson && !isSwipeExercise;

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
                      exerciseTypeName: currentExercise.type.displayName,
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
        if (showPracticeFinishButton)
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
