import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/selectable_concept_card_widget.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

/// Widget that displays a Match Description Phrase exercise
/// Shows a description at the top and phrase cards below
/// User selects the matching phrase card
class MatchDescriptionPhraseExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome, {int? hintCount, String? failureReason})? onExerciseComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  const MatchDescriptionPhraseExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onLemmaAudioBackfilled,
  });

  @override
  State<MatchDescriptionPhraseExerciseWidget> createState() => _MatchDescriptionPhraseExerciseWidgetState();
}

class _MatchDescriptionPhraseExerciseWidgetState extends State<MatchDescriptionPhraseExerciseWidget> {
  int? _selectedCardIndex;
  bool _isCorrect = false;
  bool _hasAnswered = false;
  bool _waitingForAudio = false;
  List<Map<String, dynamic>> _allConcepts = [];
  dynamic _exerciseConceptId;
  bool _hasStartedTracking = false;
  bool _hasWrongSelection = false;

  /// Get concept ID from a concept map, checking both 'id' and 'concept_id' fields
  dynamic _getConceptId(Map<String, dynamic> concept) {
    return concept['id'] ?? concept['concept_id'];
  }

  @override
  void initState() {
    super.initState();
    _resetState();
    _startTracking();
  }

  @override
  void didUpdateWidget(MatchDescriptionPhraseExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset state when exercise changes (check both ID and concept ID)
    final oldConceptId = _getConceptId(oldWidget.exercise.concept);
    final newConceptId = _getConceptId(widget.exercise.concept);
    if (oldWidget.exercise.id != widget.exercise.id || 
        oldConceptId != newConceptId) {
      _resetState();
      _startTracking();
    }
  }
  
  void _startTracking() {
    if (!_hasStartedTracking && widget.onExerciseStart != null) {
      _hasStartedTracking = true;
      widget.onExerciseStart!(widget.exercise);
    }
  }

  void _resetState() {
    _exerciseConceptId = _getConceptId(widget.exercise.concept);
    _initializeConcepts();
    if (mounted) {
      setState(() {
        _selectedCardIndex = null;
        _isCorrect = false;
        _hasAnswered = false;
        _waitingForAudio = false;
        _hasStartedTracking = false;
        _hasWrongSelection = false;
      });
    } else {
      // If not mounted, set directly (shouldn't happen, but safe)
      _selectedCardIndex = null;
      _isCorrect = false;
      _hasAnswered = false;
      _waitingForAudio = false;
      _hasStartedTracking = false;
      _hasWrongSelection = false;
    }
  }

  void _initializeConcepts() {
    // Clear existing concepts first
    _allConcepts = [];
    
    // Get all concepts from exerciseData
    if (widget.exercise.exerciseData != null) {
      final allConceptsData = widget.exercise.exerciseData!['all_concepts'] as List<dynamic>?;
      if (allConceptsData != null) {
        _allConcepts = allConceptsData
            .map((c) => c as Map<String, dynamic>)
            .toList();
      }
    }
  }

  /// Compare two IDs, handling different types (int, String, etc.)
  bool _compareIds(dynamic id1, dynamic id2) {
    if (id1 == null || id2 == null) return false;
    // Convert both to strings for comparison to handle type mismatches
    return id1.toString() == id2.toString();
  }

  void _handleCardTap(int index) {
    // Don't allow selection after answering (waiting for feedback or next card)
    if (_hasAnswered) return;

    // Check immediately
    setState(() {
      _selectedCardIndex = index;
      final selectedConcept = _allConcepts[index];
      
      // Check if selected card matches the exercise's concept
      // Ensure proper type comparison for IDs
      final selectedConceptId = _getConceptId(selectedConcept);
      final isCorrect = _compareIds(selectedConceptId, _exerciseConceptId);
      _isCorrect = isCorrect;
      _hasAnswered = true;
      // If correct, we'll wait for audio to finish
      _waitingForAudio = isCorrect;
      
      // Track wrong selection
      if (!isCorrect) {
        _hasWrongSelection = true;
      }
    });

    // Only proceed to next card if correct (and after audio finishes)
    if (_isCorrect) {
      // Report completion
      if (widget.onExerciseComplete != null) {
        final outcome = _hasWrongSelection ? ExerciseOutcome.failed : ExerciseOutcome.succeeded;
        widget.onExerciseComplete!(
          widget.exercise,
          outcome,
          failureReason: _hasWrongSelection ? 'Wrong answer selected first' : null,
        );
      }
      
      // Audio will autoplay, and we'll wait for onPlaybackComplete callback
      // Add a timeout fallback in case audio doesn't play or fails (e.g., no audio available)
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && _isCorrect && _waitingForAudio) {
          // Audio didn't complete within timeout, proceed anyway
          setState(() {
            _waitingForAudio = false;
          });
          widget.onComplete();
        }
      });
    } else {
      // If wrong, show feedback and allow retry after a delay
      // Autoplay will happen automatically since card is selected
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && !_isCorrect) {
          setState(() {
            _selectedCardIndex = null;
            _hasAnswered = false;
          });
        }
      });
    }
  }

  void _handleCorrectAnswerAudioComplete() {
    // Only proceed if we're still waiting for audio and answer is still correct
    if (mounted && _isCorrect && _waitingForAudio) {
      setState(() {
        _waitingForAudio = false;
      });
      widget.onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    
    // Get the exercise concept (the one we're matching to)
    final exerciseConcept = widget.exercise.concept;
    final learningLemma = exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) {
      widget.onComplete();
      return const SizedBox.shrink();
    }

    final learningDescription = learningLemma['description'] as String?;
    final learningLanguageCode =
        (learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final applyDescriptionSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );

    if (learningDescription == null || learningDescription.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.description_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No description available for this concept',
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
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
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
          // Description at the top (centered)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 42.0, vertical: 24.0),
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: textSpansForSingleScriptPhrase(
                    learningLanguageCode == 'ev'
                        ? transcribeToTengwar(learningDescription)
                        : learningDescription,
                    Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.8),
                        ) ??
                        TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.8),
                        ),
                    scriptName: learningScriptMeta.scriptName,
                    scriptCode: learningScriptMeta.scriptCode,
                    learningFontSizeFromApi: learningScriptMeta.learningFontSize,
                    useTengwarFont: learningLanguageCode == 'ev',
                    applyDbScriptSizing: applyDescriptionSizing,
                    learningFontSizingContext: learningFontSizingContext,
                  ),
                ),
                textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                textAlign: TextAlign.center,
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Concept options - show phrase cards
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              children: _allConcepts.asMap().entries.map((entry) {
                final index = entry.key;
                final concept = entry.value;
                final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
                final nativeLemma = concept['native_lemma'] as Map<String, dynamic>?;
                final conceptId = _getConceptId(concept);
                
                if (learningLemma == null) {
                  return const SizedBox.shrink();
                }

                final isSelected = _selectedCardIndex == index;
                final isCorrectAnswer = _compareIds(conceptId, _exerciseConceptId);

                return SelectableConceptCardWidget(
                  learningLemma: learningLemma,
                  nativeLemma: nativeLemma,
                  conceptId: conceptId,
                  isSelected: isSelected,
                  isCorrectAnswer: isCorrectAnswer,
                  hasAnswered: _hasAnswered,
                  isCorrect: _isCorrect,
                  onTap: () => _handleCardTap(index),
                  displayMode: CardDisplayMode.phrase,
                  sessionLearningLanguageCode: widget.learningLanguage,
                  onLemmaAudioBackfilled: widget.onLemmaAudioBackfilled,
                  // Only listen to playback complete for the correct answer when it's selected
                  onPlaybackComplete: (isSelected && isCorrectAnswer && _isCorrect && _waitingForAudio)
                      ? _handleCorrectAnswerAudioComplete
                      : null,
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

