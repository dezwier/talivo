import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_state_helpers.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

/// Widget that displays a Match Image Audio exercise
/// Shows an image at the top and audio buttons in a grid below
/// User selects the matching audio button
class MatchImageAudioExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;
  /// Notifies when the shared Next button may be shown (audio option selected).
  final ValueChanged<bool>? onCanSubmitChanged;

  const MatchImageAudioExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onLemmaAudioBackfilled,
    this.onCanSubmitChanged,
  });

  @override
  State<MatchImageAudioExerciseWidget> createState() =>
      _MatchImageAudioExerciseWidgetState();
}

/// Global key type for accessing widget state
typedef MatchImageAudioExerciseWidgetKey
    = GlobalKey<_MatchImageAudioExerciseWidgetState>;

class _MatchImageAudioExerciseWidgetState
    extends State<MatchImageAudioExerciseWidget> {
  int? _selectedCardIndex;
  bool _isCorrect = false;
  bool _hasAnswered = false;
  List<Map<String, dynamic>> _allConcepts = [];
  int? _exerciseConceptId;
  bool _hasStartedTracking = false;
  bool _hasWrongSelection = false;

  bool get _canSubmitAnswer =>
      _selectedCardIndex != null && !_hasAnswered;

  void _notifyCanSubmitChanged() {
    widget.onCanSubmitChanged?.call(_canSubmitAnswer);
  }

  @override
  void initState() {
    super.initState();
    _resetState();
    _startTracking();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notifyCanSubmitChanged();
    });
  }

  @override
  void didUpdateWidget(MatchImageAudioExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (didExerciseIdentityChange(oldWidget.exercise, widget.exercise)) {
      _resetState();
      _startTracking();
    } else if (!identical(oldWidget.exercise, widget.exercise)) {
      _initializeConcepts();
      if (mounted) setState(() {});
    }
  }

  void _startTracking() {
    if (!_hasStartedTracking && widget.onExerciseStart != null) {
      _hasStartedTracking = true;
      widget.onExerciseStart!(widget.exercise);
    }
  }

  void _resetState() {
    _exerciseConceptId = widget.exercise.concept.conceptIdAsInt;
    _initializeConcepts();
    if (mounted) {
      setState(() {
        _selectedCardIndex = null;
        _isCorrect = false;
        _hasAnswered = false;
        _hasStartedTracking = false;
        _hasWrongSelection = false;
      });
      _notifyCanSubmitChanged();
    } else {
      _selectedCardIndex = null;
      _isCorrect = false;
      _hasAnswered = false;
      _hasStartedTracking = false;
      _hasWrongSelection = false;
    }
  }

  void _initializeConcepts() {
    _allConcepts = extractAllExerciseConcepts(widget.exercise);
  }

  /// Play audio for a specific button index
  Future<void> _playAudioForButton(int index) async {
    if (index < 0 || index >= _allConcepts.length) return;

    final concept = _allConcepts[index];
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return;

    final learningLemmaId = learningLemma['id'] as int?;
    if (learningLemmaId == null) return;

    if (LemmaAudioService.isLemmaCurrentlyPlaying(learningLemmaId)) return;

    try {
      await LemmaAudioService.playLemma(
        lemmaId: learningLemmaId,
        audioPath: learningLemma['audio_path'] as String?,
        onAudioBackfilled: (url) {
          final backfill = widget.onLemmaAudioBackfilled;
          if (backfill != null) {
            unawaited(backfill(lemmaId: learningLemmaId, audioPath: url));
          }
        },
      );
    } catch (_) {
      // Silent failure — the audio button is one of many tappable options;
      // a snackbar would be noisy mid-exercise.
    }
  }

  void _handleButtonTap(int index) {
    // Don't allow selection after answering
    if (_hasAnswered) return;

    setState(() {
      _selectedCardIndex = index;
    });
    _notifyCanSubmitChanged();

    // Play audio for the selected button
    _playAudioForButton(index);
  }

  /// Check answer if selection is made but not answered yet
  /// Called by carousel's Next button
  bool checkAnswerIfNeeded() {
    if (_selectedCardIndex == null || _hasAnswered) {
      return false;
    }

    // Validate the selection
    final selectedConcept = _allConcepts[_selectedCardIndex!];
    final selectedConceptId = selectedConcept.conceptId;
    final isCorrect = exerciseIdsEqual(selectedConceptId, _exerciseConceptId);

    setState(() {
      _isCorrect = isCorrect;
      _hasAnswered = true;

      // Track wrong selection
      if (!isCorrect) {
        _hasWrongSelection = true;
      }
    });
    _notifyCanSubmitChanged();

    if (_isCorrect) {
      // Report completion
      if (widget.onExerciseComplete != null) {
        final outcome = _hasWrongSelection
            ? ExerciseOutcome.failed
            : ExerciseOutcome.succeeded;
        widget.onExerciseComplete!(
          widget.exercise,
          outcome,
          failureReason:
              _hasWrongSelection ? 'Wrong answer selected first' : null,
        );
      }

      // Show green feedback, wait 1 second, then proceed
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted && _isCorrect) {
          widget.onComplete();
        }
      });
    } else {
      // Show red feedback, allow retry after a delay
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && !_isCorrect) {
          setState(() {
            _selectedCardIndex = null;
            _hasAnswered = false;
          });
          _notifyCanSubmitChanged();
        }
      });
    }

    return true; // Answer was checked
  }

  @override
  Widget build(BuildContext context) {
    // Get the exercise concept (the one we're matching to)
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = resolveAssetUrl(exerciseConcept['image_url'] as String?);

    if (imageUrl == null || imageUrl.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No image available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    if (_allConcepts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No concepts available',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image at the top (centered)
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 78.0, vertical: 24.0),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(
                  maxWidth: 300,
                  maxHeight: 300,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12.0),
                  child: AspectRatio(
                    aspectRatio: 1.0,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 1024,
                      cacheHeight: 1024,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: Icon(
                            Icons.broken_image,
                            size: 64,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.3),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Audio buttons in a grid
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 78.0),
            child: ListenableBuilder(
              listenable: LemmaAudioService.playingLemmaIdNotifier,
              builder: (context, _) {
                final playingLemmaId =
                    LemmaAudioService.playingLemmaIdNotifier.value;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    crossAxisSpacing: 12.0,
                    mainAxisSpacing: 12.0,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: _allConcepts.length,
                  itemBuilder: (context, index) {
                    final concept = _allConcepts[index];
                    final learningLemma =
                        concept['learning_lemma'] as Map<String, dynamic>?;

                    if (learningLemma == null) {
                      return const SizedBox.shrink();
                    }

                    final conceptId = concept.conceptId;
                    final learningLemmaId = learningLemma['id'] as int?;
                    final isThisButtonPlaying = learningLemmaId != null &&
                        playingLemmaId == learningLemmaId;

                    final isSelected = _selectedCardIndex == index;
                    final isCorrectAnswer =
                        exerciseIdsEqual(conceptId, _exerciseConceptId);

                    // Determine border color based on state
                    Color borderColor;
                    Color backgroundColor;

                    final defaultBorderColor = Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.2);
                    final defaultBackgroundColor =
                        Theme.of(context).colorScheme.surface;

                    if (_hasAnswered) {
                      if (_isCorrect) {
                        // After correct answer, only highlight the correct one
                        if (isCorrectAnswer) {
                          borderColor = Colors.green;
                          backgroundColor = Colors.green.withValues(alpha: 0.1);
                        } else {
                          borderColor = defaultBorderColor;
                          backgroundColor = defaultBackgroundColor;
                        }
                      } else {
                        // After wrong answer, only show red on selected wrong one
                        if (isSelected) {
                          borderColor = Colors.red;
                          backgroundColor = Colors.red.withValues(alpha: 0.1);
                        } else {
                          borderColor = defaultBorderColor;
                          backgroundColor = defaultBackgroundColor;
                        }
                      }
                    } else if (isSelected) {
                      // Before answering, show primary color for selected
                      borderColor = Theme.of(context).colorScheme.primary;
                      backgroundColor =
                          Theme.of(context).colorScheme.primaryContainer;
                    } else {
                      borderColor = defaultBorderColor;
                      backgroundColor = defaultBackgroundColor;
                    }

                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        color: backgroundColor,
                        border: Border.all(
                          color: borderColor,
                          width: (_hasAnswered &&
                                  (isCorrectAnswer ||
                                      (isSelected && !_isCorrect)))
                              ? 2
                              : 1,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: (_hasAnswered || isThisButtonPlaying)
                              ? null
                              : () => _handleButtonTap(index),
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            children: [
                              Center(
                                child: Icon(
                                  Icons.volume_up,
                                  size: 24,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(
                                          alpha:
                                              isThisButtonPlaying ? 0.35 : 0.7),
                                ),
                              ),
                              if (_hasAnswered && isSelected)
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: _isCorrect
                                          ? Colors.green.withValues(alpha: 0.9)
                                          : Colors.red.withValues(alpha: 0.9),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.2),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      _isCorrect ? Icons.check : Icons.close,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // Description of selected button
          if (_selectedCardIndex != null &&
              _selectedCardIndex! < _allConcepts.length)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 56.0, vertical: 26.0),
              child: Builder(
                builder: (context) {
                  final selectedConcept = _allConcepts[_selectedCardIndex!];
                  final learningLemma = selectedConcept['learning_lemma']
                      as Map<String, dynamic>?;
                  final description = learningLemma?['description'] as String?;

                  if (description == null || description.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  final lang =
                      (learningLemma?['language_code'] as String? ?? '')
                          .toLowerCase();
                  final meta = scriptMetaFromLemmaJson(learningLemma);
                  final applyDescriptionSizing =
                      applyLearningScriptDbFontSizingForLemma(
                    lemmaLanguageCode: lang,
                    sessionLearningLanguageCode: widget.learningLanguage,
                    entryKind: entryKindFromLemmaJson(learningLemma),
                  );
                  final learningFontSizingContext =
                      learningFontSizingContextFromSessionCodes(
                    sessionLearningLanguageCode: widget.learningLanguage,
                    sessionNativeLanguageCode: widget.nativeLanguage,
                  );
                  final display = lang == 'ev'
                      ? transcribeToTengwar(description)
                      : description;
                  return Text.rich(
                    TextSpan(
                      children: textSpansForSingleScriptPhrase(
                        display,
                        Theme.of(context).textTheme.bodyLarge ??
                            const TextStyle(),
                        scriptName: meta.scriptName,
                        scriptCode: meta.scriptCode,
                        learningFontSizeFromApi: meta.learningFontSize,
                        useTengwarFont: lang == 'ev',
                        applyDbScriptSizing: applyDescriptionSizing,
                        learningFontSizingContext: learningFontSizingContext,
                      ),
                    ),
                    textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                    textAlign: TextAlign.center,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
