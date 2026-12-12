import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helper.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/lesson_exercise_base.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/typed_exercise_content.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

part 'close_exercise_widget_blank_rendering.dart';
part 'close_exercise_widget_content.dart';
part 'close_exercise_widget_sections.dart';

/// Widget that displays a Close Exercise
/// Shows an image at the top, native phrase below, and learning phrase with random words replaced by input fields
/// User types the missing words to complete the phrase
class CloseExerciseWidget extends LessonExerciseWidget {
  const CloseExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
  });

  @override
  State<CloseExerciseWidget> createState() => _CloseExerciseWidgetState();
}

class _CloseExerciseWidgetState extends State<CloseExerciseWidget>
    with
        LessonExerciseStateMixin<CloseExerciseWidget>,
        TypedExerciseStateMixin<CloseExerciseWidget> {
  List<String> _allWords = [];
  List<String> _wordLeadingPunctuation =
      []; // Leading punctuation (e.g. «) shown before word/blank
  List<String> _wordTrailingPunctuation =
      []; // Trailing punctuation (e.g. ; , .) shown after word/blank
  List<int> _blankIndices = []; // Indices of words that should be blank
  final List<String> _blankInputs = []; // Current input for each blank word
  int _currentBlankIndex = 0; // Which blank word is currently being filled
  TextEditingController? _inputController;
  FocusNode? _inputFocusNode;
  final List<bool> _isCorrect = []; // Track if each word is correct
  int _previousInputLength =
      0; // Track previous input length to detect backspace
  int _blankAdvanceToken = 0; // Cancels stale delayed "next blank" callbacks
  Timer? _cursorBlinkTimer;
  bool _showBlinkCursor = true;

  @override
  FocusNode? get exerciseFocusNode => _inputFocusNode;

  @override
  void initState() {
    super.initState();
    _cursorBlinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted || hasAnswered || waitingForAudio.value) return;
      setState(() {
        _showBlinkCursor = !_showBlinkCursor;
      });
    });
    resetExerciseState();
    startTracking();
  }

  @override
  void didUpdateWidget(CloseExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (exerciseChanged(oldWidget)) {
      resetExerciseState();
      startTracking();
    }
  }

  @override
  void dispose() {
    _cursorBlinkTimer?.cancel();
    _inputController?.dispose();
    _inputFocusNode?.dispose();
    super.dispose();
  }

  @override
  void initializeExercise() {
    _blankAdvanceToken++;
    _initializeWords();
  }

  /// Build the full phrase as the user entered it (blanks filled with _blankInputs).
  String get _userPhrase {
    final parts = <String>[];
    for (int i = 0; i < _allWords.length; i++) {
      final isBlank = _blankIndices.contains(i);
      final blankIdx = _blankIndices.indexOf(i);
      final word = isBlank && blankIdx >= 0 && blankIdx < _blankInputs.length
          ? _blankInputs[blankIdx]
          : _allWords[i];
      final leading =
          i < _wordLeadingPunctuation.length ? _wordLeadingPunctuation[i] : '';
      final trailing = i < _wordTrailingPunctuation.length
          ? _wordTrailingPunctuation[i]
          : '';
      parts.add(leading + word + trailing);
    }
    return parts.join(' ');
  }

  void _initializeWords() {
    // Dispose old controller and focus node
    _inputController?.dispose();
    _inputFocusNode?.dispose();

    _blankInputs.clear();
    _isCorrect.clear();
    _currentBlankIndex = 0;
    _showBlinkCursor = true;

    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    if (learningLemma == null) {
      originalPhrase = '';
      _allWords = [];
      _wordLeadingPunctuation = [];
      _wordTrailingPunctuation = [];
      _blankIndices = [];
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    originalPhrase = phrase.trim();

    // Split phrase by whitespace.
    // Typable "word" content is any non-ignored Unicode text, while
    // leading/trailing punctuation remains visible but is not required.
    _allWords = [];
    _wordLeadingPunctuation = [];
    _wordTrailingPunctuation = [];
    final wordParts =
        originalPhrase.split(RegExp(r'\s+')).where((w) => w.trim().isNotEmpty);
    String pendingLeadingPunctuation = '';

    for (final wordPart in wordParts) {
      final trimmed = wordPart.trim();
      final tokenParts = _splitTokenPunctuation(trimmed);
      if (tokenParts.word.isNotEmpty) {
        _wordLeadingPunctuation
            .add(pendingLeadingPunctuation + tokenParts.leading);
        _allWords.add(tokenParts.word);
        _wordTrailingPunctuation.add(tokenParts.trailing);
        pendingLeadingPunctuation = '';
      } else {
        // No typable word content (e.g. emoji-only token): treat as punctuation and ignore for blanks/evaluation.
        if (_allWords.isNotEmpty) {
          final last = _wordTrailingPunctuation.length - 1;
          _wordTrailingPunctuation[last] =
              _wordTrailingPunctuation[last] + trimmed;
        } else {
          pendingLeadingPunctuation += trimmed;
        }
      }
    }

    if (_allWords.isEmpty) {
      _blankIndices = [];
      return;
    }

    // Get blank configuration from exerciseData
    // Supports either 'blankCount' (exact number) or 'blankPercentage' (percentage of words)
    final exerciseData = widget.exercise.exerciseData;
    final blankCount = exerciseData?['blankCount'] as int?;
    final blankPercentage = exerciseData?['blankPercentage'] as double?;

    // Calculate number of blanks to use
    int numBlanks;
    // Single-word sentence: always blank it regardless of config
    if (_allWords.length == 1) {
      numBlanks = 1;
    } else if (blankCount != null) {
      numBlanks = min(blankCount, _allWords.length);
    } else if (blankPercentage != null) {
      if (blankPercentage >= 1.0) {
        // 100% missing: all words blank
        numBlanks = _allWords.length;
      } else {
        numBlanks = (_allWords.length * blankPercentage).round();
        numBlanks = min(numBlanks, _allWords.length - 1);
        numBlanks = max(numBlanks, 1);
      }
    } else {
      numBlanks = min(1, _allWords.length - 1);
    }

    // Select random indices to blank out
    final random = Random();
    final availableIndices = List.generate(_allWords.length, (i) => i);
    availableIndices.shuffle(random);
    _blankIndices = availableIndices.take(numBlanks).toList()..sort();

    // Initialize blank inputs and correctness tracking
    for (int i = 0; i < _blankIndices.length; i++) {
      _blankInputs.add('');
      _isCorrect.add(false);
    }

    // Create single input controller and focus node
    _inputController = TextEditingController();
    _inputFocusNode = FocusNode();
    _previousInputLength = 0;

    // Autofocus input field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inputFocusNode != null) {
        _inputFocusNode!.requestFocus();
      }
    });
  }

  String _removeWhitespace(String text) {
    return text.characters
        .where((char) => char.trim().isNotEmpty)
        .toList()
        .join();
  }

  String _truncateToGraphemeLength(String text, int maxLength) {
    if (maxLength <= 0) return '';
    return text.characters.take(maxLength).toString();
  }

  ({String leading, String word, String trailing}) _splitTokenPunctuation(
      String token) {
    final graphemes = token.characters.toList();
    if (graphemes.isEmpty) return (leading: '', word: '', trailing: '');

    int start = 0;
    while (start < graphemes.length &&
        isClozeIgnoredPunctuation(graphemes[start])) {
      start++;
    }

    int end = graphemes.length - 1;
    while (end >= start && isClozeIgnoredPunctuation(graphemes[end])) {
      end--;
    }

    if (start > end) return (leading: token, word: '', trailing: '');

    final leading = graphemes.take(start).toList().join();
    final word = graphemes.sublist(start, end + 1).join();
    final trailing = graphemes.skip(end + 1).toList().join();
    return (leading: leading, word: word, trailing: trailing);
  }

  void _handleTextChange(String value) {
    if (hasAnswered ||
        waitingForAudio.value ||
        _currentBlankIndex >= _blankIndices.length) {
      return;
    }

    final isComposing = _inputController?.value.composing.isValid ?? false;

    // Ignore empty values (happens when controller is cleared programmatically)
    if (value.isEmpty && _previousInputLength == 0) {
      return;
    }

    // Detect backspace (input length decreased)
    final isBackspace = value.length < _previousInputLength && value.isNotEmpty;
    final wasBackspaceToEmpty = value.isEmpty && _previousInputLength > 0;

    if (wasBackspaceToEmpty) {
      _blankAdvanceToken++;
      // Handle backspace that cleared the field
      if (_blankInputs[_currentBlankIndex].isNotEmpty) {
        setState(() {
          _blankInputs[_currentBlankIndex] = _blankInputs[_currentBlankIndex]
              .substring(0, _blankInputs[_currentBlankIndex].length - 1);
          _isCorrect[_currentBlankIndex] = false;
        });
      } else if (_currentBlankIndex > 0) {
        // Move to previous blank if current is empty
        setState(() {
          _currentBlankIndex--;
        });
        // Update the input controller with the current value for this blank
        _inputController?.text = _blankInputs[_currentBlankIndex];
        _previousInputLength = _blankInputs[_currentBlankIndex].length;
      }
      _previousInputLength = value.length;
      return;
    }

    if (isBackspace) {
      _blankAdvanceToken++;
      // Handle backspace (partial deletion)
      if (_blankInputs[_currentBlankIndex].isNotEmpty) {
        setState(() {
          _blankInputs[_currentBlankIndex] = _blankInputs[_currentBlankIndex]
              .substring(0, _blankInputs[_currentBlankIndex].length - 1);
          _isCorrect[_currentBlankIndex] = false;
        });
      }
      _previousInputLength = value.length;
      return;
    }

    final valueWithoutWhitespace = _removeWhitespace(value);

    // While IME composition is active (e.g. handwriting -> Kanji conversion),
    // avoid programmatic controller writes that would cancel the composition.
    if (isComposing) {
      setState(() {
        _blankInputs[_currentBlankIndex] = valueWithoutWhitespace;
      });
      _previousInputLength = valueWithoutWhitespace.length;
      return;
    }

    // Limit input to the grapheme length of the expected word
    final wordIndex = _blankIndices[_currentBlankIndex];
    final expectedWord = _allWords[wordIndex];
    final maxLength = normalizeClozeText(expectedWord).characters.length;

    final limitedValue =
        _truncateToGraphemeLength(valueWithoutWhitespace, maxLength);

    // Keep the hidden TextField synchronized with the clamped value so extra
    // keystrokes are rejected immediately (no queued characters to backspace).
    if (limitedValue != valueWithoutWhitespace) {
      _inputController?.value = TextEditingValue(
        text: limitedValue,
        selection: TextSelection.collapsed(offset: limitedValue.length),
      );
    }

    // Update input (no real-time evaluation)
    setState(() {
      _blankInputs[_currentBlankIndex] = limitedValue;
    });

    _previousInputLength = limitedValue.length;

    // Check if word is complete (reached max length) and move to next blank
    // Move to next blank when input reaches the expected word's character length
    final isWordComplete =
        normalizeClozeText(limitedValue).characters.length >= maxLength;

    // If word is complete, move to next blank (but don't evaluate correctness yet)
    if (isWordComplete) {
      if (_currentBlankIndex < _blankIndices.length - 1) {
        final advanceToken = ++_blankAdvanceToken;
        // Move to next blank
        Future.delayed(const Duration(milliseconds: 50), () {
          if (mounted &&
              !hasAnswered &&
              !waitingForAudio.value &&
              advanceToken == _blankAdvanceToken) {
            _inputController?.clear();
            _previousInputLength = 0;
            setState(() {
              // Move to next blank
              _currentBlankIndex++;
            });
            _inputFocusNode?.requestFocus();
          }
        });
      }
    }
  }

  /// Handle tap on a blank word
  void _handleBlankTap(int blankIndex) {
    if (hasAnswered ||
        waitingForAudio.value ||
        blankIndex >= _blankIndices.length) {
      return;
    }
    _blankAdvanceToken++;

    final existingInput =
        blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';

    // Switch to the tapped blank while preserving existing text.
    setState(() {
      _currentBlankIndex = blankIndex;
    });

    // Mirror the tapped blank content into the hidden controller and
    // continue typing from the end.
    _inputController?.value = TextEditingValue(
      text: existingInput,
      selection: TextSelection.collapsed(offset: existingInput.length),
    );
    _previousInputLength = existingInput.length;
    // Run after the current tap sequence so parent tap handlers don't immediately unfocus it.
    focusInputAfterFrame();
  }

  /// Check if all blank words are filled (reached their max length)
  bool _areAllWordsFilled() {
    if (_blankIndices.isEmpty) return false;

    for (int i = 0; i < _blankIndices.length; i++) {
      final wordIndex = _blankIndices[i];
      final expectedWord = _allWords[wordIndex];
      final input = i < _blankInputs.length ? _blankInputs[i] : '';

      final expectedLength = normalizeClozeText(expectedWord).characters.length;
      final inputLength = normalizeClozeText(input).characters.length;
      // Check if input has reached the expected normalized length
      if (inputLength < expectedLength) {
        return false;
      }
    }

    return true;
  }

  /// Evaluate all blank words and transition to the evaluation phase in one frame.
  void _submitAnswer({bool forceSkip = false}) {
    _blankAdvanceToken++;
    if (hasAnswered || waitingForAudio.value) return;

    _inputFocusNode?.unfocus();

    setState(() {
      if (!isEvaluated) {
        isEvaluated = true;
        hasRedLetters = false;

        for (int i = 0; i < _blankIndices.length; i++) {
          final wordIndex = _blankIndices[i];
          final expectedWord = _allWords[wordIndex];
          final input = i < _blankInputs.length ? _blankInputs[i] : '';

          final isCorrect = isClozeWordCorrect(input, expectedWord);
          _isCorrect[i] = isCorrect;

          if (!isCorrect) {
            hasRedLetters = true;
          }
        }
      }
      if (forceSkip) {
        wasSkipped = true;
        hasRedLetters = true;
      }
      hasAnswered = true;
    });

    // A skip resolves as failed, so it is reported on Next.
    startAnswerFeedback();
  }

  void _handleHint() {
    if (hasAnswered ||
        waitingForAudio.value ||
        _blankIndices.isEmpty ||
        _blankInputs.length != _blankIndices.length) {
      return;
    }

    for (int i = 0; i < _blankIndices.length; i++) {
      final expectedWord = _allWords[_blankIndices[i]];
      // Already graded correct (case/accents aside): don't spend the hint here.
      if (isClozeWordCorrect(_blankInputs[i], expectedWord)) continue;
      final expectedChars = expectedWord.characters.toList();
      final inputChars = _blankInputs[i].characters.toList();
      final compareLength = max(expectedChars.length, inputChars.length);

      int? fixIndex;
      String replacement = '';
      for (int j = 0; j < compareLength; j++) {
        final expected = j < expectedChars.length ? expectedChars[j] : '';
        final actual = j < inputChars.length ? inputChars[j] : '';
        if (expected != actual) {
          fixIndex = j;
          replacement = expected;
          break;
        }
      }
      if (fixIndex == null) continue;

      final updatedChars = List<String>.from(inputChars);
      if (fixIndex < updatedChars.length) {
        updatedChars[fixIndex] = replacement;
      } else {
        updatedChars.add(replacement);
      }
      final corrected = updatedChars.join();

      setState(() {
        recordHint();
        _blankInputs[i] = corrected;
        _currentBlankIndex = i;
      });

      _inputController?.value = TextEditingValue(
        text: corrected,
        selection: TextSelection.collapsed(offset: corrected.length),
      );
      _previousInputLength = corrected.length;
      _inputFocusNode?.requestFocus();
      return;
    }
  }

  void _handleSkip() {
    if (hasAnswered || waitingForAudio.value) return;
    _submitAnswer(forceSkip: true);
  }

  @override
  Widget build(BuildContext context) => _buildCloseExerciseBody(context);
}
