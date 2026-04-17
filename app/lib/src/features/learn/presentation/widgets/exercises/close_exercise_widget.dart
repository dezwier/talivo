import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';

/// Intent for Next button action
class _NextButtonIntent extends Intent {
  const _NextButtonIntent();
}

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

  const CloseExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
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
  bool _waitingForAudio = false;
  bool _hasAnswered = false;
  dynamic _exerciseConceptId;
  bool _hasStartedTracking = false;
  int _hintCount = 0;
  bool _hasRedLetters = false;
  bool _isEvaluated = false;
  bool _userOverruleCorrect = false;
  bool _outcomeReported = false;

  /// Get concept ID from a concept map, checking both 'id' and 'concept_id' fields
  dynamic _getConceptId(Map<String, dynamic> concept) {
    return concept['id'] ?? concept['concept_id'];
  }

  dynamic _getLearningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  @override
  void initState() {
    super.initState();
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
    _inputController?.dispose();
    _inputFocusNode?.dispose();
    super.dispose();
  }

  void _resetState() {
    _blankAdvanceToken++;
    _exerciseConceptId = _getConceptId(widget.exercise.concept);
    _initializeWords();
    if (mounted) {
      setState(() {
        _isComplete = false;
        _hasAnswered = false;
        _waitingForAudio = false;
        _hasStartedTracking = false;
        _hintCount = 0;
        _hasRedLetters = false;
        _isEvaluated = false;
        _userOverruleCorrect = false;
        _outcomeReported = false;
      });
    } else {
      _isComplete = false;
      _hasAnswered = false;
      _waitingForAudio = false;
      _hasStartedTracking = false;
      _hintCount = 0;
      _hasRedLetters = false;
      _isEvaluated = false;
      _userOverruleCorrect = false;
      _outcomeReported = false;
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

  List<String> _splitWords(String phrase) {
    final parts =
        phrase.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return parts.toList();
  }

  /// Build colored "You wrote" line: user phrase with per-character colors by word (same as cloze free).
  Widget _buildColoredUserLine(String userText) {
    final userWords = _splitWords(userText);
    final expectedWords = _splitWords(_originalPhrase);
    final baseStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ) ??
        const TextStyle(fontWeight: FontWeight.w500);

    final spans = <TextSpan>[];
    for (int wi = 0; wi < userWords.length; wi++) {
      final userWord = userWords[wi];
      final expectedWord = wi < expectedWords.length ? expectedWords[wi] : '';
      final colors = getClozeLetterColors(userWord, expectedWord);
      for (int i = 0; i < userWord.length; i++) {
        final color = i < colors.length ? colors[i] : Colors.red;
        spans.add(TextSpan(
          text: userWord[i],
          style: baseStyle.copyWith(color: color),
        ));
      }
      if (wi < userWords.length - 1) {
        spans.add(TextSpan(text: ' ', style: baseStyle));
      }
    }
    return RichText(
      text: TextSpan(children: spans),
    );
  }

  void _initializeWords() {
    // Dispose old controller and focus node
    _inputController?.dispose();
    _inputFocusNode?.dispose();

    _blankInputs.clear();
    _isCorrect.clear();
    _currentBlankIndex = 0;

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
        _waitingForAudio ||
        _currentBlankIndex >= _blankIndices.length) return;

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

    // Limit input to the grapheme length of the expected word
    final wordIndex = _blankIndices[_currentBlankIndex];
    final expectedWord = _allWords[wordIndex];
    final maxLength = normalizeClozeText(expectedWord).characters.length;

    final limitedValue =
        _truncateToGraphemeLength(valueWithoutWhitespace, maxLength);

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
              !_waitingForAudio &&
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
    if (_hasAnswered || _waitingForAudio) return;

    setState(() {
      _isComplete = true;
      _hasAnswered = true;
      _waitingForAudio = true;
    });

    // Report outcome immediately only when no errors (same as cloze free); defer if _hasRedLetters so user can overrule
    if (!_hasRedLetters && widget.onExerciseComplete != null) {
      _outcomeReported = true;
      final outcome = _hintCount > 0
          ? ExerciseOutcome.neededHints
          : ExerciseOutcome.succeeded;
      widget.onExerciseComplete!(
        widget.exercise,
        outcome,
        hintCount: _hintCount,
      );
    }

    // Unfocus input field
    _inputFocusNode?.unfocus();

    // Audio will be played by LemmaAudioPlayer widget.
    // onPlaybackComplete only clears _waitingForAudio so the Next button appears;
    // user must press Next to continue (same as cloze free exercise).
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted && _isComplete && _waitingForAudio) {
        setState(() {
          _waitingForAudio = false;
        });
      }
    });
  }

  /// Called when user presses Next after audio has finished; continues to next exercise.
  void _handleSecondNext() {
    if (!_hasAnswered || _waitingForAudio) return;
    if (!_outcomeReported && widget.onExerciseComplete != null) {
      _outcomeReported = true;
      widget.onExerciseComplete!(
        widget.exercise,
        _userOverruleCorrect
            ? ExerciseOutcome.succeeded
            : ExerciseOutcome.failed,
        hintCount: _hintCount,
        failureReason: _hasRedLetters ? 'Red letters shown' : null,
      );
    }
    widget.onComplete();
  }

  /// Handle tap on a blank word
  void _handleBlankTap(int blankIndex) {
    if (_hasAnswered || _waitingForAudio || blankIndex >= _blankIndices.length)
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
    _inputFocusNode?.requestFocus();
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
    if (_isEvaluated || _hasAnswered || _waitingForAudio) return;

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

        // If word is incorrect, check if it will show any red letters
        if (!isCorrect) {
          final letterColors = getClozeLetterColors(input, expectedWord);
          if (letterColors.any((c) => c == Colors.red)) {
            _hasRedLetters = true;
          }
        }
      }
    });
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
    final canEdit = !_hasAnswered && !_waitingForAudio;
    final focusedOutline = canEdit && isCurrentBlank && !isFullyTyped;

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
          width: focusedOutline ? 1.5 : 1,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  /// Build a RichText widget for a completed word with colored letters
  /// Only shows colors when word is fully typed (same number of letters)
  Widget _buildColoredWord(int blankIndex) {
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

    // Create base style once - use exact same style for all cases
    final baseTextStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ) ??
        const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1);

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
        final placeholderText =
            List<String>.filled(remainingChars, '_').join('\u2009');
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
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          wordWidget,
          if (trailingPunct.isNotEmpty)
            Text(
              trailingPunct,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final phraseHorizontalPadding = screenWidth < 380 ? 16.0 : 24.0;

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
    final scriptHint = _buildScriptHint(learningLemma);

    final showNextButton =
        (!_hasAnswered && !_waitingForAudio && _areAllWordsFilled()) ||
            (_hasAnswered && !_waitingForAudio);

    return Shortcuts(
      shortcuts: {
        if (showNextButton)
          const SingleActivator(LogicalKeyboardKey.enter): _NextButtonIntent(),
      },
      child: Actions(
        actions: {
          _NextButtonIntent: CallbackAction<_NextButtonIntent>(
            onInvoke: (_) {
              if (_hasAnswered && !_waitingForAudio) {
                _handleSecondNext();
              } else {
                _evaluateAllWords();
                _handleComplete();
              }
              return null;
            },
          ),
        },
        child: Stack(
          children: [
            GestureDetector(
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              behavior: HitTestBehavior.translucent,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Image at the top (centered)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(78.0, 24.0, 78.0, 12),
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
                                cacheWidth: 600,
                                cacheHeight: 600,
                                filterQuality: FilterQuality.low,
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

                    // Native language phrase below image
                    if (nativeLemma != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Center(
                          child: Text(
                            nativeLemma['translation'] as String? ?? '',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.7),
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    if (scriptHint != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Center(
                          child: Text(
                            scriptHint,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),

                    const SizedBox(height: 16),

                    // Learning language phrase: blanks while answering, or "You wrote" / "Correct" block when done (same as cloze free)
                    Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: phraseHorizontalPadding),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (!_hasAnswered || !_isEvaluated) ...[
                            // Build phrase with words and underscores (while answering)
                            Wrap(
                              spacing: 7,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children:
                                  List.generate(_allWords.length, (index) {
                                final isBlank = _blankIndices.contains(index);
                                final blankIndex =
                                    isBlank ? _blankIndices.indexOf(index) : -1;
                                final leading =
                                    index < _wordLeadingPunctuation.length
                                        ? _wordLeadingPunctuation[index]
                                        : '';
                                final trailing =
                                    index < _wordTrailingPunctuation.length
                                        ? _wordTrailingPunctuation[index]
                                        : '';

                                if (isBlank && blankIndex >= 0) {
                                  return _buildColoredWord(blankIndex);
                                } else {
                                  return Text(
                                    leading + _allWords[index] + trailing,
                                    style:
                                        Theme.of(context).textTheme.bodyLarge,
                                  );
                                }
                              }),
                            ),
                          ] else ...[
                            // After submit: error = You wrote / Correct / overrule; correct = one phrase in green
                            const SizedBox(height: 8),
                            if (_hasRedLetters) ...[
                              Text(
                                'You wrote:',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                              ),
                              const SizedBox(height: 4),
                              _buildColoredUserLine(_userPhrase),
                              const SizedBox(height: 12),
                              Text(
                                'Correct:',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _originalPhrase,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                      color: Colors.green,
                                      fontWeight: FontWeight.w500,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              CheckboxListTile(
                                value: _userOverruleCorrect,
                                onChanged: (value) {
                                  setState(() {
                                    _userOverruleCorrect = value ?? false;
                                  });
                                },
                                title: Text(
                                  'My answer was correct',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ] else ...[
                              Text(
                                _originalPhrase,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                      color: Colors.green,
                                      fontWeight: FontWeight.w500,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                          // Hidden TextField to capture input
                          if (!_hasAnswered &&
                              !_waitingForAudio &&
                              _inputController != null &&
                              _inputFocusNode != null)
                            SizedBox(
                              width: 0,
                              height: 0,
                              child: TextField(
                                controller: _inputController,
                                focusNode: _inputFocusNode,
                                autofocus: true,
                                onChanged: _handleTextChange,
                                onSubmitted: (String value) {
                                  // Handle Enter key when all words are filled
                                  if (_areAllWordsFilled() &&
                                      !_hasAnswered &&
                                      !_waitingForAudio) {
                                    // Evaluate all words first
                                    _evaluateAllWords();
                                    // Then handle completion
                                    _handleComplete();
                                  }
                                },
                                style:
                                    const TextStyle(color: Colors.transparent),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            // Hidden audio player for autoplay
            if (learningLemmaId != null &&
                _isComplete &&
                _hasAnswered &&
                _waitingForAudio)
              Positioned(
                left: -1000,
                top: -1000,
                child: LemmaAudioPlayer(
                  lemmaId: learningLemmaId,
                  audioPath: learningAudioPath,
                  term: learningTerm,
                  languageCode: learningLanguageCode,
                  autoPlay: true,
                  onPlaybackComplete: () {
                    if (mounted && _isComplete && _waitingForAudio) {
                      setState(() {
                        _waitingForAudio = false;
                      });
                    }
                  },
                ),
              ),
            // Next button - Bottom Right (when all words filled to submit, or after audio to continue)
            if (showNextButton)
              Positioned(
                right: 16,
                bottom: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Material(
                      color: Theme.of(context)
                          .colorScheme
                          .surface
                          .withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(28),
                      elevation: 4,
                      shadowColor: Colors.black.withValues(alpha: 0.2),
                      child: InkWell(
                        onTap: () {
                          if (_hasAnswered && !_waitingForAudio) {
                            _handleSecondNext();
                          } else {
                            _evaluateAllWords();
                            _handleComplete();
                          }
                        },
                        borderRadius: BorderRadius.circular(28),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Next',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
