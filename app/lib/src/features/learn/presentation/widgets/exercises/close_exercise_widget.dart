import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/close_exercise_intents.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:provider/provider.dart';

/// Widget that displays a Close Exercise
/// Shows an image at the top, native phrase below, and learning phrase with random words replaced by input fields
/// User types the missing words to complete the phrase
class CloseExerciseWidget extends StatefulWidget {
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

  const CloseExerciseWidget({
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
  State<CloseExerciseWidget> createState() => _CloseExerciseWidgetState();
}

class _CloseExerciseWidgetState extends State<CloseExerciseWidget> {
  List<String> _allWords = [];
  List<String> _wordLeadingPunctuation =
      []; // Leading punctuation (e.g. «) shown before word/blank
  List<String> _wordTrailingPunctuation =
      []; // Trailing punctuation (e.g. ; , .) shown after word/blank
  List<int> _blankIndices = []; // Indices of words that should be blank
  List<String> _blankInputs = []; // Current input for each blank word
  int _currentBlankIndex = 0; // Which blank word is currently being filled
  TextEditingController? _inputController;
  FocusNode? _inputFocusNode;
  List<bool> _isCorrect = []; // Track if each word is correct
  int _previousInputLength =
      0; // Track previous input length to detect backspace
  int _blankAdvanceToken = 0; // Cancels stale delayed "next blank" callbacks
  String _originalPhrase = '';
  bool _isComplete = false;
  /// Updates without [setState] when autoplay finishes so the evaluation card is not rebuilt
  /// (avoids [DictionaryItemWidget] face re-measure / [AnimatedSize] jump).
  final ValueNotifier<bool> _waitingForAudio = ValueNotifier<bool>(false);
  bool _hasAnswered = false;
  bool _hasStartedTracking = false;
  int _hintCount = 0;
  bool _hasRedLetters = false;
  bool _isEvaluated = false;
  bool _outcomeReported = false;
  bool _hintUsed = false;
  bool _wasSkipped = false;
  bool _markAsCorrectOverride = false;
  Timer? _cursorBlinkTimer;
  bool _showBlinkCursor = true;

  /// Get concept ID from a concept map, checking both 'id' and 'concept_id' fields.
  /// API always returns ints; null only when neither key is present.
  int? _getConceptId(Map<String, dynamic> concept) {
    return (concept['id'] ?? concept['concept_id']) as int?;
  }

  dynamic _getLearningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  @override
  void initState() {
    super.initState();
    _cursorBlinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted || _hasAnswered || _waitingForAudio.value) return;
      setState(() {
        _showBlinkCursor = !_showBlinkCursor;
      });
    });
    _resetState();
    _startTracking();
  }

  @override
  void didUpdateWidget(CloseExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset state when exercise changes (check both ID and concept ID)
    final oldConceptId = _getConceptId(oldWidget.exercise.concept);
    final newConceptId = _getConceptId(widget.exercise.concept);
    final oldScriptIdentity =
        _getLearningScriptIdentity(oldWidget.exercise.concept);
    final newScriptIdentity =
        _getLearningScriptIdentity(widget.exercise.concept);
    if (oldWidget.exercise.id != widget.exercise.id ||
        oldConceptId != newConceptId ||
        oldScriptIdentity != newScriptIdentity) {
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

  @override
  void dispose() {
    _cursorBlinkTimer?.cancel();
    _waitingForAudio.dispose();
    _inputController?.dispose();
    _inputFocusNode?.dispose();
    super.dispose();
  }

  void _resetState() {
    _blankAdvanceToken++;
    _initializeWords();
    final imageUrl = widget.exercise.concept['image_url'] as String?;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      unawaited(ConceptImageCache.getImageBytes(imageUrl));
    }
    if (mounted) {
      setState(() {
        _isComplete = false;
        _hasAnswered = false;
        _waitingForAudio.value = false;
        _hasStartedTracking = false;
        _hintCount = 0;
        _hasRedLetters = false;
        _isEvaluated = false;
        _outcomeReported = false;
        _hintUsed = false;
        _wasSkipped = false;
        _markAsCorrectOverride = false;
      });
    } else {
      _isComplete = false;
      _hasAnswered = false;
      _waitingForAudio.value = false;
      _hasStartedTracking = false;
      _hintCount = 0;
      _hasRedLetters = false;
      _isEvaluated = false;
      _outcomeReported = false;
      _hintUsed = false;
      _wasSkipped = false;
      _markAsCorrectOverride = false;
    }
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

  List<String> _languagesToShow(PairedDictionaryItem item) {
    return exerciseLanguagesToShow(
      item,
      nativeLanguage: widget.nativeLanguage,
      learningLanguage: widget.learningLanguage,
    );
  }

  Map<String, bool> _languageVisibility(List<String> codes) {
    return exerciseLanguageVisibility(codes);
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
      _originalPhrase = '';
      _allWords = [];
      _wordLeadingPunctuation = [];
      _wordTrailingPunctuation = [];
      _blankIndices = [];
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    _originalPhrase = phrase.trim();

    // Split phrase by whitespace.
    // Typable "word" content is any non-ignored Unicode text, while
    // leading/trailing punctuation remains visible but is not required.
    _allWords = [];
    _wordLeadingPunctuation = [];
    _wordTrailingPunctuation = [];
    final wordParts =
        _originalPhrase.split(RegExp(r'\s+')).where((w) => w.trim().isNotEmpty);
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

  String _humanizeScriptCode(String scriptCode) {
    return scriptCode
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  String? _buildScriptHint(Map<String, dynamic>? learningLemma) {
    if (learningLemma == null) return null;
    final scriptCount = learningLemma['language_script_count'] as int?;
    if (scriptCount != null && scriptCount < 2) return null;
    final scriptName = (learningLemma['script_name'] as String?)?.trim();
    if (scriptName != null && scriptName.isNotEmpty) {
      return 'Script: $scriptName';
    }
    final scriptCode = (learningLemma['script_code'] as String?)?.trim();
    if (scriptCode == null || scriptCode.isEmpty) return null;
    return 'Script: ${_humanizeScriptCode(scriptCode)}';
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
    if (_hasAnswered ||
        _waitingForAudio.value ||
        _currentBlankIndex >= _blankIndices.length) return;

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
              !_hasAnswered &&
              !_waitingForAudio.value &&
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

  void _handleComplete() {
    _blankAdvanceToken++;
    if (_hasAnswered || _waitingForAudio.value) return;

    setState(() {
      _isComplete = true;
      _hasAnswered = true;
      _waitingForAudio.value = true;
    });

    // Report outcome immediately only when successful; failures are reported on Next.
    final resolvedOutcome = _resolveOutcome();
    if (resolvedOutcome == ExerciseOutcome.succeeded &&
        widget.onExerciseComplete != null) {
      _outcomeReported = true;
      widget.onExerciseComplete!(
        widget.exercise,
        resolvedOutcome,
        hintCount: _hintCount,
      );
    }

    // Unfocus input field
    _inputFocusNode?.unfocus();

    // Audio will be played by LemmaAudioPlayer widget.
    // onPlaybackComplete only clears _waitingForAudio so the Next button appears;
    // user must press Next to continue (same as cloze free exercise).
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && _isComplete && _waitingForAudio.value) {
        _waitingForAudio.value = false;
      }
    });
  }

  /// Called when user presses Next after audio has finished; continues to next exercise.
  void _handleSecondNext() {
    if (!_hasAnswered || _waitingForAudio.value) return;
    if (!_outcomeReported && widget.onExerciseComplete != null) {
      _outcomeReported = true;
      widget.onExerciseComplete!(
        widget.exercise,
        _resolveOutcome(),
        hintCount: _hintCount,
        failureReason: _failureReason(),
      );
    }
    widget.onComplete();
  }

  /// Handle tap on a blank word
  void _handleBlankTap(int blankIndex) {
    if (_hasAnswered || _waitingForAudio.value || blankIndex >= _blankIndices.length)
      return;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasAnswered || _waitingForAudio.value) return;
      _inputFocusNode?.requestFocus();
    });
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

  /// Evaluate all blank words at once
  void _evaluateAllWords() {
    if (_isEvaluated || _hasAnswered || _waitingForAudio.value) return;

    setState(() {
      _isEvaluated = true;
      _hasRedLetters = false; // Reset before checking

      // Evaluate all blanks
      for (int i = 0; i < _blankIndices.length; i++) {
        final wordIndex = _blankIndices[i];
        final expectedWord = _allWords[wordIndex];
        final input = i < _blankInputs.length ? _blankInputs[i] : '';

        // Use shared normalized comparison to allow base letters (e.g., 'u' for 'ù', 'a' for 'à')
        final isCorrect = isClozeWordCorrect(input, expectedWord);
        _isCorrect[i] = isCorrect;

        // Any incorrect word is a failed attempt, even if letters are only
        // out of order (orange) and none are red.
        if (!isCorrect) {
          _hasRedLetters = true;
        }
      }
    });
  }

  bool get _isFailureAttempt => _hasRedLetters || _hintUsed || _wasSkipped;
  bool get _isEffectiveFailureAttempt =>
      _isFailureAttempt && !_markAsCorrectOverride;

  ExerciseOutcome _resolveOutcome() {
    if (_isEffectiveFailureAttempt) return ExerciseOutcome.failed;
    return ExerciseOutcome.succeeded;
  }

  String? _failureReason() {
    if (_wasSkipped) return 'Skipped';
    if (_hintUsed) return 'Hint used';
    if (_hasRedLetters) return 'Red letters shown';
    return null;
  }

  void _handleHint() {
    if (_hasAnswered ||
        _waitingForAudio.value ||
        _blankIndices.isEmpty ||
        _blankInputs.length != _blankIndices.length) {
      return;
    }

    for (int i = 0; i < _blankIndices.length; i++) {
      final expectedWord = _allWords[_blankIndices[i]];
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
        _hintUsed = true;
        _hintCount++;
        _blankInputs[i] = corrected;
        _currentBlankIndex = i;
        _isEvaluated = false;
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
    if (_hasAnswered || _waitingForAudio.value) return;

    _blankAdvanceToken++;
    if (!_isEvaluated) {
      _evaluateAllWords();
    }

    setState(() {
      _wasSkipped = true;
      _hasRedLetters = true;
    });

    _handleComplete();
  }

  /// Get the color for a letter at a specific position in a completed word
  /// Returns: Colors.green for correct position, Colors.orange for wrong position but present, Colors.red for not present
  Color _getLetterColor(int blankIndex, int letterIndex) {
    if (blankIndex >= _blankIndices.length) return Colors.red;

    final wordIndex = _blankIndices[blankIndex];
    final expectedWord = _allWords[wordIndex];
    final input =
        blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';

    final colors = getClozeLetterColors(input, expectedWord);
    if (letterIndex < colors.length) {
      return colors[letterIndex];
    }
    return Colors.red;
  }

  /// Minimum inner width so the blank reads like an [InputDecoration]-sized field
  /// for the expected number of normalized characters.
  double _minBlankFieldInnerWidth(TextStyle style, int normalizedCharCount) {
    final n = normalizedCharCount <= 0 ? 1 : normalizedCharCount;
    final painter = TextPainter(
      text: TextSpan(text: 'M' * n, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.size.width;
  }

  /// Outlined, filled container matching Material text fields (visual only).
  Widget _wrapBlankAsTextField({
    required Widget child,
    required TextStyle measureStyle,
    required int normalizedCharCount,
    required bool isCurrentBlank,
    required bool isFullyTyped,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final innerMin =
        _minBlankFieldInnerWidth(measureStyle, normalizedCharCount);
    final canEdit = !_hasAnswered && !_waitingForAudio.value;
    final focusedOutline = canEdit && isCurrentBlank;
    const borderWidth = 1.5;

    return Container(
      constraints: BoxConstraints(minWidth: innerMin + 8),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: focusedOutline
              ? scheme.primary.withValues(alpha: 0.78)
              : scheme.outline.withValues(alpha: 0.3),
          width: borderWidth,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  /// Build a RichText widget for a completed word with colored letters
  /// Only shows colors when word is fully typed (same number of letters)
  Widget _buildColoredWord(
    int blankIndex, {
    required TextStyle scaledInputBaseStyle,
  }) {
    if (blankIndex >= _blankIndices.length) return const SizedBox.shrink();

    final wordIndex = _blankIndices[blankIndex];
    final expectedWord = _allWords[wordIndex];
    final leadingPunct = wordIndex < _wordLeadingPunctuation.length
        ? _wordLeadingPunctuation[wordIndex]
        : '';
    final trailingPunct = wordIndex < _wordTrailingPunctuation.length
        ? _wordTrailingPunctuation[wordIndex]
        : '';
    final input =
        blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';
    final isWordCorrect =
        blankIndex < _isCorrect.length ? _isCorrect[blankIndex] : false;
    final isCurrentBlank = blankIndex == _currentBlankIndex;

    final baseTextStyle = scaledInputBaseStyle;
    final punctAdjacentStyle = scaledInputBaseStyle.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    );

    // Build the widget
    Widget wordWidget;

    // Use normalized lengths to determine if word is complete
    // This allows base letters (e.g., 'u' for 'ù') to be considered complete
    final normalizedExpected = normalizeClozeText(expectedWord);
    final normalizedInput = normalizeClozeText(input);
    final isFullyTyped = normalizedInput.characters.length ==
        normalizedExpected.characters.length;

    // Only show colors when evaluation has occurred and word is fully typed
    if (!_isEvaluated || !isFullyTyped) {
      // Not fully typed yet or not evaluated, show normal display with underscores
      // Show actual input characters, then underscores for remaining normalized positions
      final spans = <TextSpan>[];

      // Show all input characters as typed
      for (int i = 0; i < input.length; i++) {
        // Determine color: green if evaluated and correct, otherwise normal color
        // Don't use grey for completed words that aren't currently focused
        final isWordFilled = normalizedInput.characters.length >=
            normalizedExpected.characters.length;
        spans.add(TextSpan(
          text: input[i],
          style: baseTextStyle.copyWith(
            color: (_isEvaluated && isWordCorrect)
                ? Colors.green
                : (isCurrentBlank && !isWordFilled
                    ? Colors.grey[800] // Dark gray for focused incomplete word
                    : Theme.of(context)
                        .colorScheme
                        .onSurface), // Normal color for completed or unfocused words
          ),
        ));
      }

      // Placeholders for remaining normalized positions (thin space so each slot reads clearly)
      final remainingChars = normalizedExpected.characters.length -
          normalizedInput.characters.length;
      if (remainingChars > 0) {
        final scheme = Theme.of(context).colorScheme;
        final placeholderStyle = baseTextStyle.copyWith(
          color: scheme.onSurfaceVariant.withValues(
            alpha: isCurrentBlank ? 0.75 : 0.55,
          ),
          fontWeight: FontWeight.w600,
        );
        String placeholderText;
        if (isCurrentBlank &&
            !_hasAnswered &&
            !_waitingForAudio.value &&
            _showBlinkCursor) {
          // Blink the active cursor slot on the first remaining underscore.
          final slots = List<String>.filled(remainingChars, '_');
          slots[0] = '\u2007';
          placeholderText = slots.join('\u2009');
        } else {
          placeholderText =
              List<String>.filled(remainingChars, '_').join('\u2009');
        }
        spans.add(TextSpan(text: placeholderText, style: placeholderStyle));
      }
      wordWidget = _wrapBlankAsTextField(
        measureStyle: baseTextStyle,
        normalizedCharCount: normalizedExpected.characters.length,
        isCurrentBlank: isCurrentBlank,
        isFullyTyped: isFullyTyped,
        child: DefaultTextStyle(
          style: baseTextStyle,
          child: Text.rich(
            TextSpan(children: spans),
          ),
        ),
      );
    } else {
      // Word is fully typed and evaluated, show colored letters
      // If word is correct, show all green
      if (isWordCorrect) {
        wordWidget = Text(
          expectedWord,
          style: baseTextStyle.copyWith(
            color: Colors.green,
          ),
        );
      } else {
        // Build text spans with colors for each letter (keep same style, only change color)
        // Use normalized length to handle cases where base letters match accented characters
        final spans = <TextSpan>[];
        final displayLength =
            normalizedInput.length; // Use normalized length for display
        for (int i = 0; i < displayLength && i < input.length; i++) {
          final color = _getLetterColor(blankIndex, i);
          spans.add(TextSpan(
            text: input[i],
            style: baseTextStyle.copyWith(
              color: color,
            ),
          ));
        }

        wordWidget = DefaultTextStyle(
          style: baseTextStyle,
          child: Text.rich(
            TextSpan(
              children: spans,
            ),
          ),
        );
      }
    }

    // Make the word tappable and include leading/trailing punctuation (shown but not required to type)
    return GestureDetector(
      onTap: () => _handleBlankTap(blankIndex),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingPunct.isNotEmpty)
            Text(
              leadingPunct,
              style: punctAdjacentStyle,
            ),
          wordWidget,
          if (trailingPunct.isNotEmpty)
            Text(
              trailingPunct,
              style: punctAdjacentStyle,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const contentHorizontalPadding = 32.0;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    const nextButtonHeight = 48.0;
    const nextButtonMargin = 16.0;
    final safeBottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomNextButtonSlotHeight =
        nextButtonHeight + (nextButtonMargin * 2) + safeBottomInset;

    // Get the exercise concept
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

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

    if (learningLemma == null || _originalPhrase.isEmpty || _allWords.isEmpty) {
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
              'No phrase available for this concept',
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

    // Hidden audio player for autoplay when correct
    final learningLemmaId = learningLemma['id'] as int?;
    final learningAudioPath = learningLemma['audio_path'] as String?;
    final learningTerm = learningLemma['translation'] as String?;
    final learningLanguageCode =
        (learningLemma['language_code'] as String? ?? '').toLowerCase();
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((lg) => lg.hasGender)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((lg) => lg.hasMultipleArticles)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final scriptHint = _buildScriptHint(learningLemma);
    final scriptLabel =
        scriptHint?.replaceFirst(RegExp(r'^Script:\s*', caseSensitive: false), '');
    final nativeTranslation =
        (nativeLemma?['translation'] as String? ?? '').trim();
    final translationWithScript = nativeTranslation.isEmpty
        ? (scriptLabel == null || scriptLabel.isEmpty
            ? ''
            : '($scriptLabel)')
        : (scriptLabel == null || scriptLabel.isEmpty
            ? nativeTranslation
            : '$nativeTranslation ($scriptLabel)');
    final translationLineMeta = nativeTranslation.isNotEmpty
        ? scriptMetaFromLemmaJson(nativeLemma)
        : scriptMetaFromLemmaJson(learningLemma);
    final translationLineEv = nativeTranslation.isNotEmpty
        ? (nativeLemma?['language_code'] as String? ?? '').toLowerCase() ==
            'ev'
        : learningLanguageCode == 'ev';
    final translationDisplay = translationLineEv
        ? transcribeToTengwar(translationWithScript)
        : translationWithScript;
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final closeLearningEv = learningLanguageCode == 'ev';
    final applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );
    final closeBlankTypingStyle = scriptScaledLemmaTextStyle(
      Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ) ??
          const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
      scriptName: learningScriptMeta.scriptName,
      scriptCode: learningScriptMeta.scriptCode,
      learningFontSizeFromApi: learningScriptMeta.learningFontSize,
      disableScaling: closeLearningEv,
      applyDbScriptSizing: applyExerciseSizing,
      learningFontSizingContext: learningFontSizingContext,
    ).copyWith(fontFamily: closeLearningEv ? 'TengwarAnnatar' : null);
    final closeRevealedPhraseRichBaseStyle =
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .copyWith(
      fontFamily: closeLearningEv ? 'TengwarAnnatar' : null,
    );
    final applyTranslationScriptSizing =
        applyExerciseSizing && nativeTranslation.isEmpty;
    final evalItem =
        PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final entryKind = evalItem
        ?.getCardByLanguage(learningLanguageCode)
        ?.entryKind
        ?.trim()
        .toLowerCase();
    final evaluationLayout = exerciseEvaluationLayoutForEntryKind(entryKind);

    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && _areAllWordsFilled();
    final showActionButtons = !_hasAnswered && !_waitingForAudio.value;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard =
        evalItem != null && evalLanguages.isNotEmpty;
    final evaluationCardKey = ValueKey<String>('cloze_eval_${widget.exercise.id}');

    DictionaryItemWidget buildEvaluationCard() {
      return DictionaryItemWidget(
        key: evaluationCardKey,
        item: evalItem!,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: _languageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showTopicIconsInCenteredMetadata: true,
        showLongPressActions: false,
        showActionButtons: false,
        editEnabled: false,
        editDisabledMessage: '',
        onEditPressed: () {},
        learnEnabled: false,
        learnDisabledMessage: '',
        onLearnPressed: () {},
        reportEnabled: false,
        reportDisabledMessage: '',
        onReportPressed: () {},
        autoPlayImmersionFaceAudio: false,
        useHubScrollableFaces: true,
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        evaluationData: DictionaryItemEvaluationData(
          languageCode: learningLanguageCode,
          isSuccess: !_isFailureAttempt,
          isNeutral: _wasSkipped || _hintUsed,
          enteredText: _userPhrase,
          correctText: _originalPhrase,
          layout: evaluationLayout,
          scriptHint: scriptHint,
        ),
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _waitingForAudio,
      builder: (context, waitingAudio, scrollChild) {
        final showContinueButton = _hasAnswered && !waitingAudio;
        final showEnterShortcut =
            !_hasAnswered && !waitingAudio && _areAllWordsFilled();

        return Shortcuts(
          shortcuts: {
            if (showEnterShortcut || showContinueButton)
              const SingleActivator(LogicalKeyboardKey.enter): const CloseExerciseNextIntent(),
          },
          child: Actions(
            actions: {
              CloseExerciseNextIntent: CallbackAction<CloseExerciseNextIntent>(
                onInvoke: (_) {
                  if (_hasAnswered && !waitingAudio) {
                    _handleSecondNext();
                  } else {
                    _evaluateAllWords();
                    _handleComplete();
                  }
                  return null;
                },
              ),
              CloseExerciseSkipIntent: CallbackAction<CloseExerciseSkipIntent>(
                onInvoke: (_) {
                  _handleSkip();
                  return null;
                },
              ),
              CloseExerciseHintIntent: CallbackAction<CloseExerciseHintIntent>(
                onInvoke: (_) {
                  _handleHint();
                  return null;
                },
              ),
            },
            child: Stack(
              children: [
                scrollChild!,
                if (showEvaluationOnly)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: nextButtonHeight,
                        child: Opacity(
                          opacity: showContinueButton ? 1 : 0,
                          child: IgnorePointer(
                            ignoring: !showContinueButton,
                            child: ExerciseNextButton(
                              onPressed: _handleSecondNext,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (learningLemmaId != null &&
                    _isComplete &&
                    _hasAnswered &&
                    waitingAudio)
                  Positioned(
                    left: -1000,
                    top: -1000,
                    child: LemmaAudioPlayer(
                      lemmaId: learningLemmaId,
                      audioPath: learningAudioPath,
                      term: learningTerm,
                      languageCode: learningLanguageCode,
                      useTermOverrideWhenGenerating: true,
                      autoPlay: true,
                      onAudioUrlUpdated: widget.onLemmaAudioBackfilled == null
                          ? null
                          : (String url) {
                              unawaited(
                                widget.onLemmaAudioBackfilled!(
                                  lemmaId: learningLemmaId,
                                  audioPath: url,
                                ),
                              );
                            },
                      onPlaybackComplete: () {
                        if (mounted &&
                            _isComplete &&
                            _waitingForAudio.value) {
                          _waitingForAudio.value = false;
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
      child: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canRenderEvaluationCard && !showEvaluationOnly)
                Offstage(
                  offstage: true,
                  child: buildEvaluationCard(),
                ),
              if (!showEvaluationOnly) ...[
                _CloseExerciseImageHeader(imageUrl: imageUrl),
                _CloseExercisePhraseBlock(
                  contentHorizontalPadding: contentHorizontalPadding,
                  keyboardInset: keyboardInset,
                  translationDisplay: translationDisplay,
                  translationWithScript: translationWithScript,
                  translationLineMeta: translationLineMeta,
                  translationLineEv: translationLineEv,
                  applyTranslationScriptSizing: applyTranslationScriptSizing,
                  learningFontSizingContext: learningFontSizingContext,
                  allWords: _allWords,
                  wordLeadingPunctuation: _wordLeadingPunctuation,
                  wordTrailingPunctuation: _wordTrailingPunctuation,
                  blankIndices: _blankIndices,
                  learningScriptMeta: learningScriptMeta,
                  applyExerciseSizing: applyExerciseSizing,
                  closeLearningEv: closeLearningEv,
                  closeBlankTypingStyle: closeBlankTypingStyle,
                  closeRevealedPhraseRichBaseStyle:
                      closeRevealedPhraseRichBaseStyle,
                  hasAnswered: _hasAnswered,
                  waitingForAudio: _waitingForAudio.value,
                  inputController: _inputController,
                  inputFocusNode: _inputFocusNode,
                  showActionButtons: showActionButtons,
                  showEnterButton: showEnterButton,
                  buildColoredWord: _buildColoredWord,
                  onSkip: _handleSkip,
                  onHint: _handleHint,
                  onEnter: () {
                    _evaluateAllWords();
                    _handleComplete();
                  },
                  onTextChange: _handleTextChange,
                  onTextSubmitted: (String value) {
                    if (_areAllWordsFilled() &&
                        !_hasAnswered &&
                        !_waitingForAudio.value) {
                      _evaluateAllWords();
                      _handleComplete();
                    }
                  },
                ),
              ] else ...[
                _CloseExerciseEvaluationOverlay(
                  bottomNextButtonSlotHeight: bottomNextButtonSlotHeight,
                  showEvaluationOnly: showEvaluationOnly,
                  canRenderEvaluationCard: canRenderEvaluationCard,
                  buildEvaluationCard: buildEvaluationCard,
                  closeLearningEv: closeLearningEv,
                  originalPhrase: _originalPhrase,
                  closeRevealedPhraseRichBaseStyle:
                      closeRevealedPhraseRichBaseStyle,
                  learningScriptMeta: learningScriptMeta,
                  applyExerciseSizing: applyExerciseSizing,
                  learningFontSizingContext: learningFontSizingContext,
                  hasRedLetters: _hasRedLetters,
                  markAsCorrectOverride: _markAsCorrectOverride,
                  onMarkAsCorrectChanged: (bool value) {
                    setState(() {
                      _markAsCorrectOverride = value;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Image at the top of the close exercise (centered, 300x300 max).
class _CloseExerciseImageHeader extends StatelessWidget {
  final String imageUrl;

  const _CloseExerciseImageHeader({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(78.0, 16.0, 78.0, 12),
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
    );
  }
}

/// Native translation line + learning phrase (with blank inputs) +
/// hidden TextField + Skip/Hint/Enter action buttons.
class _CloseExercisePhraseBlock extends StatelessWidget {
  final double contentHorizontalPadding;
  final double keyboardInset;
  final String translationDisplay;
  final String translationWithScript;
  final ({String? scriptName, String? scriptCode, double? learningFontSize})
      translationLineMeta;
  final bool translationLineEv;
  final bool applyTranslationScriptSizing;
  final LearningFontSizingContext? learningFontSizingContext;
  final List<String> allWords;
  final List<String> wordLeadingPunctuation;
  final List<String> wordTrailingPunctuation;
  final List<int> blankIndices;
  final ({String? scriptName, String? scriptCode, double? learningFontSize})
      learningScriptMeta;
  final bool applyExerciseSizing;
  final bool closeLearningEv;
  final TextStyle closeBlankTypingStyle;
  final TextStyle closeRevealedPhraseRichBaseStyle;
  final bool hasAnswered;
  final bool waitingForAudio;
  final TextEditingController? inputController;
  final FocusNode? inputFocusNode;
  final bool showActionButtons;
  final bool showEnterButton;
  final Widget Function(int blankIndex,
      {required TextStyle scaledInputBaseStyle}) buildColoredWord;
  final VoidCallback onSkip;
  final VoidCallback onHint;
  final VoidCallback onEnter;
  final ValueChanged<String> onTextChange;
  final ValueChanged<String> onTextSubmitted;

  const _CloseExercisePhraseBlock({
    required this.contentHorizontalPadding,
    required this.keyboardInset,
    required this.translationDisplay,
    required this.translationWithScript,
    required this.translationLineMeta,
    required this.translationLineEv,
    required this.applyTranslationScriptSizing,
    required this.learningFontSizingContext,
    required this.allWords,
    required this.wordLeadingPunctuation,
    required this.wordTrailingPunctuation,
    required this.blankIndices,
    required this.learningScriptMeta,
    required this.applyExerciseSizing,
    required this.closeLearningEv,
    required this.closeBlankTypingStyle,
    required this.closeRevealedPhraseRichBaseStyle,
    required this.hasAnswered,
    required this.waitingForAudio,
    required this.inputController,
    required this.inputFocusNode,
    required this.showActionButtons,
    required this.showEnterButton,
    required this.buildColoredWord,
    required this.onSkip,
    required this.onHint,
    required this.onEnter,
    required this.onTextChange,
    required this.onTextSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        if (translationWithScript.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: contentHorizontalPadding,
            ),
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: textSpansForSingleScriptPhrase(
                    translationDisplay,
                    Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.7),
                            ) ??
                        TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                    scriptName: translationLineMeta.scriptName,
                    scriptCode: translationLineMeta.scriptCode,
                    learningFontSizeFromApi:
                        translationLineMeta.learningFontSize,
                    useTengwarFont: translationLineEv,
                    applyDbScriptSizing: applyTranslationScriptSizing,
                    learningFontSizingContext: learningFontSizingContext,
                  ),
                ),
                textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Padding(
          padding:
              EdgeInsets.symmetric(horizontal: contentHorizontalPadding),
          child: LayoutBuilder(
            builder: (context, constraints) {
              Widget leftContent = Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: List.generate(allWords.length, (index) {
                      final isBlank = blankIndices.contains(index);
                      final blankIndex =
                          isBlank ? blankIndices.indexOf(index) : -1;
                      final leading = index < wordLeadingPunctuation.length
                          ? wordLeadingPunctuation[index]
                          : '';
                      final trailing = index < wordTrailingPunctuation.length
                          ? wordTrailingPunctuation[index]
                          : '';

                      if (isBlank && blankIndex >= 0) {
                        return buildColoredWord(
                          blankIndex,
                          scaledInputBaseStyle: closeBlankTypingStyle,
                        );
                      }
                      final revealedSegment =
                          leading + allWords[index] + trailing;
                      return Text.rich(
                        TextSpan(
                          children: textSpansForSingleScriptPhrase(
                            closeLearningEv
                                ? transcribeToTengwar(revealedSegment)
                                : revealedSegment,
                            closeRevealedPhraseRichBaseStyle,
                            scriptName: learningScriptMeta.scriptName,
                            scriptCode: learningScriptMeta.scriptCode,
                            learningFontSizeFromApi:
                                learningScriptMeta.learningFontSize,
                            useTengwarFont: closeLearningEv,
                            applyDbScriptSizing: applyExerciseSizing,
                            learningFontSizingContext:
                                learningFontSizingContext,
                          ),
                        ),
                        textHeightBehavior:
                            kScriptAwareRichTextHeightBehavior,
                      );
                    }),
                  ),
                ],
              );

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: leftContent),
                ],
              );
            },
          ),
        ),
        if (!hasAnswered &&
            !waitingForAudio &&
            inputController != null &&
            inputFocusNode != null)
          Offstage(
            offstage: true,
            child: TextField(
              controller: inputController,
              focusNode: inputFocusNode,
              autofocus: true,
              showCursor: false,
              cursorColor: Colors.transparent,
              cursorWidth: 0,
              cursorOpacityAnimates: false,
              autocorrect: false,
              enableSuggestions: true,
              enableInteractiveSelection: false,
              onChanged: onTextChange,
              onSubmitted: onTextSubmitted,
              style: const TextStyle(color: Colors.transparent),
              decoration: const InputDecoration(
                border: InputBorder.none,
              ),
            ),
          ),
        SizedBox(height: 16 + keyboardInset),
        if (showActionButtons)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 60.0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSkip,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Skip'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onHint,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: const Icon(Icons.lightbulb_outline),
                    label: const Text('Hint'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: showEnterButton ? onEnter : null,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: const Icon(Icons.keyboard_return),
                    label: const Text('Enter'),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// Post-answer evaluation footer (revealed phrase or evaluation card +
/// optional "Mark as correct" override + bottom slot reserved for the
/// floating Next button).
class _CloseExerciseEvaluationOverlay extends StatelessWidget {
  final double bottomNextButtonSlotHeight;
  final bool showEvaluationOnly;
  final bool canRenderEvaluationCard;
  final Widget Function() buildEvaluationCard;
  final bool closeLearningEv;
  final String originalPhrase;
  final TextStyle closeRevealedPhraseRichBaseStyle;
  final ({String? scriptName, String? scriptCode, double? learningFontSize})
      learningScriptMeta;
  final bool applyExerciseSizing;
  final LearningFontSizingContext? learningFontSizingContext;
  final bool hasRedLetters;
  final bool markAsCorrectOverride;
  final ValueChanged<bool> onMarkAsCorrectChanged;

  const _CloseExerciseEvaluationOverlay({
    required this.bottomNextButtonSlotHeight,
    required this.showEvaluationOnly,
    required this.canRenderEvaluationCard,
    required this.buildEvaluationCard,
    required this.closeLearningEv,
    required this.originalPhrase,
    required this.closeRevealedPhraseRichBaseStyle,
    required this.learningScriptMeta,
    required this.applyExerciseSizing,
    required this.learningFontSizingContext,
    required this.hasRedLetters,
    required this.markAsCorrectOverride,
    required this.onMarkAsCorrectChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: canRenderEvaluationCard
              ? buildEvaluationCard()
              : Text.rich(
                  TextSpan(
                    children: textSpansForSingleScriptPhrase(
                      closeLearningEv
                          ? transcribeToTengwar(originalPhrase)
                          : originalPhrase,
                      closeRevealedPhraseRichBaseStyle,
                      scriptName: learningScriptMeta.scriptName,
                      scriptCode: learningScriptMeta.scriptCode,
                      learningFontSizeFromApi:
                          learningScriptMeta.learningFontSize,
                      useTengwarFont: closeLearningEv,
                      applyDbScriptSizing: applyExerciseSizing,
                      learningFontSizingContext: learningFontSizingContext,
                    ),
                  ),
                  textAlign: TextAlign.center,
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                ),
        ),
        if (hasRedLetters)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Mark as correct'),
                  Checkbox(
                    value: markAsCorrectOverride,
                    visualDensity: VisualDensity.compact,
                    onChanged: (value) =>
                        onMarkAsCorrectChanged(value ?? false),
                  ),
                ],
              ),
            ),
          ),
        SizedBox(
          height: showEvaluationOnly ? bottomNextButtonSlotHeight : 24,
        ),
      ],
    );
  }
}
