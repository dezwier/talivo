import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_segmentation.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/constants/script_font_scales.dart'
    show LearningFontSizingContext;
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

part 'scaffold_from_image_exercise_input.dart';
part 'scaffold_from_image_exercise_content.dart';

/// Widget that displays a Scaffold From Image exercise
/// Shows an image at the top, phrase builder in the middle, and shuffled word buttons at the bottom
/// User builds the phrase by selecting words in the correct order
class ScaffoldFromImageExerciseWidget extends StatefulWidget {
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

  const ScaffoldFromImageExerciseWidget({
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
  State<ScaffoldFromImageExerciseWidget> createState() =>
      _ScaffoldFromImageExerciseWidgetState();
}

class _ScaffoldFromImageExerciseWidgetState
    extends State<ScaffoldFromImageExerciseWidget> {
  List<String> _selectedWords = [];
  List<String> _availableWords = [];
  List<String> _expectedWords = []; // The correct order of words
  ExerciseSegmentationMode _segmentationMode = ExerciseSegmentationMode.word;
  List<bool?> _wordCorrectness =
      []; // null = not checked, true = correct, false = incorrect
  String _originalPhrase = '';
  bool _hasAnswered = false;
  bool _hasStartedTracking = false;
  bool _hasWrongOrder = false;

  @override
  void initState() {
    super.initState();
    _resetState();
    _startTracking();
  }

  @override
  void didUpdateWidget(ScaffoldFromImageExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset state when exercise changes (check both ID and concept ID)
    final oldConceptId = oldWidget.exercise.concept.conceptIdAsInt;
    final newConceptId = widget.exercise.concept.conceptIdAsInt;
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
    _initializeWords();
    if (mounted) {
      setState(() {
        _selectedWords = [];
        _wordCorrectness = [];
        _hasAnswered = false;
        _hasStartedTracking = false;
        _hasWrongOrder = false;
      });
    } else {
      _selectedWords = [];
      _wordCorrectness = [];
      _hasAnswered = false;
      _hasStartedTracking = false;
      _hasWrongOrder = false;
    }
  }

  void _initializeWords() {
    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    if (learningLemma == null) {
      _originalPhrase = '';
      _availableWords = [];
      _expectedWords = [];
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    _originalPhrase = phrase.trim();

    final segmentation = segmentForScaffold(_originalPhrase);
    _expectedWords =
        segmentation.units.map((unit) => unit.toLowerCase()).toList();
    _segmentationMode = segmentation.mode;

    // Shuffle words using exercise ID as seed for consistency
    final random = Random(widget.exercise.id.hashCode);
    _availableWords = List<String>.from(_expectedWords)..shuffle(random);
  }

  /// Get the full image URL
  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }

    // Build base URL
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    } else {
      // Otherwise, prepend the API base URL
      final cleanUrl =
          imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  void _handleWordButtonTap(int availableIndex) {
    if (_hasAnswered) return;
    if (availableIndex < 0 || availableIndex >= _availableWords.length) return;
    final word = _availableWords[availableIndex];

    final selectedIndex = _selectedWords.length;
    bool isCorrect = false;

    if (selectedIndex < _expectedWords.length) {
      // Normalize both words for comparison (case-insensitive, trimmed)
      final expectedWord = _expectedWords[selectedIndex].toLowerCase().trim();
      final tappedWord = word.toLowerCase().trim();
      isCorrect = expectedWord == tappedWord;
    }

    setState(() {
      _selectedWords.add(word);
      _wordCorrectness.add(isCorrect);
      _availableWords.removeAt(availableIndex);

      // Track wrong order
      if (!isCorrect && !_hasWrongOrder) {
        _hasWrongOrder = true;
      }
    });

    // Check if all words are selected and all are correct
    if (_availableWords.isEmpty) {
      final allCorrect = _wordCorrectness.every((correct) => correct == true);
      if (allCorrect) {
        _handleComplete();
      }
    }
  }

  void _handlePhraseWordTap(int index) {
    if (_hasAnswered) return;

    final word = _selectedWords[index];
    setState(() {
      _selectedWords.removeAt(index);
      _wordCorrectness.removeAt(index);
      _availableWords.add(word);

      // Re-check all remaining words after removal
      _recheckAllWords();
    });
  }

  void _recheckAllWords() {
    // Re-evaluate correctness of all selected words
    _wordCorrectness.clear();
    for (int i = 0; i < _selectedWords.length; i++) {
      if (i < _expectedWords.length) {
        final expectedWord = _expectedWords[i].toLowerCase().trim();
        final selectedWord = _selectedWords[i].toLowerCase().trim();
        final isCorrect = expectedWord == selectedWord;
        _wordCorrectness.add(isCorrect);

        // Track wrong order
        if (!isCorrect && !_hasWrongOrder) {
          _hasWrongOrder = true;
        }
      } else {
        _wordCorrectness.add(false);
        if (!_hasWrongOrder) {
          _hasWrongOrder = true;
        }
      }
    }
  }

  void _handleResetAll() {
    if (_hasAnswered) return;

    setState(() {
      // Move all selected words back to available
      _availableWords.addAll(_selectedWords);
      _selectedWords.clear();
      _wordCorrectness.clear();
      // Re-shuffle available words
      final random = Random(widget.exercise.id.hashCode);
      _availableWords.shuffle(random);
    });
  }

  void _handleComplete() {
    setState(() {
      _hasAnswered = true;
    });

    // Determine outcome
    final outcome =
        _hasWrongOrder ? ExerciseOutcome.failed : ExerciseOutcome.succeeded;

    // Report completion
    if (widget.onExerciseComplete != null) {
      widget.onExerciseComplete!(
        widget.exercise,
        outcome,
        failureReason: _hasWrongOrder ? 'Wrong order at some point' : null,
      );
    }

    _playCelebrationAudioThenAdvance();
  }

  /// Plays the lemma's pronunciation; advances exactly once when playback
  /// completes (or fails fast). The 5s timeout is a safety net for unusual
  /// platform stalls.
  void _playCelebrationAudioThenAdvance() {
    final learningLemma =
        widget.exercise.concept['learning_lemma'] as Map<String, dynamic>?;
    final lemmaId = learningLemma?['id'] as int?;

    var advanced = false;
    void advanceOnce() {
      if (advanced) return;
      advanced = true;
      if (mounted) widget.onComplete();
    }

    if (lemmaId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => advanceOnce());
      return;
    }

    unawaited(() async {
      try {
        await LemmaAudioService.playLemma(
          lemmaId: lemmaId,
          audioPath: learningLemma?['audio_path'] as String?,
          onAudioBackfilled: (url) {
            final backfill = widget.onLemmaAudioBackfilled;
            if (backfill != null) {
              unawaited(backfill(lemmaId: lemmaId, audioPath: url));
            }
          },
        );
      } catch (_) {
        // Fall through to advanceOnce below.
      } finally {
        advanceOnce();
      }
    }());

    Future.delayed(const Duration(seconds: 5), advanceOnce);
  }


  @override
  Widget build(BuildContext context) =>
      _buildScaffoldFromImageBody(context);
}
