import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';

/// Intent for Next button action
class _NextButtonIntent extends Intent {
  const _NextButtonIntent();
}

/// TextInputFormatter that only allows letters, numbers, hyphens, and apostrophes
class _LettersHyphenApostropheInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow letters (including Unicode letters for accented characters), numbers, hyphens, and apostrophes
    final allowedPattern = RegExp(r"^[a-zA-Z0-9\u00C0-\u017F\-']*$");
    
    if (newValue.text.isEmpty) {
      return newValue;
    }
    
    // Filter out any characters that don't match the pattern
    final filteredText = newValue.text
        .split('')
        .where((char) => allowedPattern.hasMatch(char))
        .join('');
    
    // If the filtered text is different, return the old value with the filtered text
    if (filteredText != newValue.text) {
      return TextEditingValue(
        text: filteredText,
        selection: TextSelection.collapsed(offset: filteredText.length),
      );
    }
    
    return newValue;
  }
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
  final Function(Exercise exercise, ExerciseOutcome outcome, {int? hintCount, String? failureReason})? onExerciseComplete;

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
  List<String> _wordPunctuation = []; // Trailing punctuation for each word
  List<int> _blankIndices = []; // Indices of words that should be blank
  List<String> _blankInputs = []; // Current input for each blank word
  int _currentBlankIndex = 0; // Which blank word is currently being filled
  TextEditingController? _inputController;
  FocusNode? _inputFocusNode;
  List<bool> _isCorrect = []; // Track if each word is correct
  int _previousInputLength = 0; // Track previous input length to detect backspace
  String _originalPhrase = '';
  bool _isComplete = false;
  bool _waitingForAudio = false;
  bool _hasAnswered = false;
  dynamic _exerciseConceptId;
  bool _hasStartedTracking = false;
  int _hintCount = 0;
  bool _hasRedLetters = false;
  bool _isEvaluated = false;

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
  void didUpdateWidget(CloseExerciseWidget oldWidget) {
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

  @override
  void dispose() {
    _inputController?.dispose();
    _inputFocusNode?.dispose();
    super.dispose();
  }

  void _resetState() {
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
      });
    } else {
      _isComplete = false;
      _hasAnswered = false;
      _waitingForAudio = false;
      _hasStartedTracking = false;
      _hintCount = 0;
      _hasRedLetters = false;
      _isEvaluated = false;
    }
  }

  void _initializeWords() {
    // Dispose old controller and focus node
    _inputController?.dispose();
    _inputFocusNode?.dispose();
    
    _blankInputs.clear();
    _isCorrect.clear();
    _currentBlankIndex = 0;

    final exerciseConcept = widget.exercise.concept;
    final learningLemma = exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    
    if (learningLemma == null) {
      _originalPhrase = '';
      _allWords = [];
      _wordPunctuation = [];
      _blankIndices = [];
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    _originalPhrase = phrase.trim();
    
    // Split phrase by spaces and separate words from trailing punctuation
    _allWords = [];
    _wordPunctuation = [];
    final wordParts = _originalPhrase.split(' ').where((w) => w.trim().isNotEmpty);
    
    for (final wordPart in wordParts) {
      // Match everything except spaces and punctuation (.!?,)
      // Keep accented letters, hyphens, apostrophes, and all other characters as part of the word
      final match = RegExp(r'^([^\s\.!?,]+)([\.!?,]*)$').firstMatch(wordPart.trim());
      if (match != null) {
        _allWords.add(match.group(1) ?? ''); // Word with all characters except .!?,
        _wordPunctuation.add(match.group(2) ?? ''); // Trailing punctuation (.!?,)
      } else {
        // Fallback: if no match, treat entire part as word
        _allWords.add(wordPart.trim());
        _wordPunctuation.add('');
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
    if (blankCount != null) {
      // Use exact number (but ensure at least 1 word remains visible)
      numBlanks = min(blankCount, _allWords.length - 1);
    } else if (blankPercentage != null) {
      // Calculate based on percentage, rounded to nearest whole number
      numBlanks = (_allWords.length * blankPercentage).round();
      // Ensure at least 1 word remains visible
      numBlanks = min(numBlanks, _allWords.length - 1);
      // Ensure at least 1 word is blank (if there are 2+ words)
      if (_allWords.length > 1) {
        numBlanks = max(numBlanks, 1);
      } else {
        // If only 1 word, don't blank it
        numBlanks = 0;
      }
    } else {
      // Default: use 1 blank if no configuration provided (and at least 2 words)
      numBlanks = _allWords.length > 1 ? min(1, _allWords.length - 1) : 0;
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

  /// Remove diacritics from a character, converting accented letters to their base equivalents
  /// For example: ù -> u, à -> a, é -> e, etc.
  String _removeDiacritics(String text) {
    const Map<String, String> diacriticsMap = {
      // a variants
      'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a', 'ą': 'a',
      'À': 'a', 'Á': 'a', 'Â': 'a', 'Ã': 'a', 'Ä': 'a', 'Å': 'a', 'Ā': 'a', 'Ă': 'a', 'Ą': 'a',
      // e variants
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e', 'ę': 'e', 'ě': 'e',
      'È': 'e', 'É': 'e', 'Ê': 'e', 'Ë': 'e', 'Ē': 'e', 'Ĕ': 'e', 'Ė': 'e', 'Ę': 'e', 'Ě': 'e',
      // i variants
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ĭ': 'i', 'į': 'i', 'ı': 'i',
      'Ì': 'i', 'Í': 'i', 'Î': 'i', 'Ï': 'i', 'Ī': 'i', 'Ĭ': 'i', 'Į': 'i', 'İ': 'i',
      // o variants
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', 'ŏ': 'o', 'ő': 'o',
      'Ò': 'o', 'Ó': 'o', 'Ô': 'o', 'Õ': 'o', 'Ö': 'o', 'Ø': 'o', 'Ō': 'o', 'Ŏ': 'o', 'Ő': 'o',
      // u variants
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ŭ': 'u', 'ů': 'u', 'ű': 'u', 'ų': 'u',
      'Ù': 'u', 'Ú': 'u', 'Û': 'u', 'Ü': 'u', 'Ū': 'u', 'Ŭ': 'u', 'Ů': 'u', 'Ű': 'u', 'Ų': 'u',
      // y variants
      'ý': 'y', 'ÿ': 'y', 'ŷ': 'y', 'ỳ': 'y', 'ȳ': 'y',
      'Ý': 'y', 'Ÿ': 'y', 'Ŷ': 'y', 'Ỳ': 'y', 'Ȳ': 'y',
      // c variants
      'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
      'Ç': 'c', 'Ć': 'c', 'Ĉ': 'c', 'Ċ': 'c', 'Č': 'c',
      // n variants
      'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n', 'ŋ': 'n',
      'Ñ': 'n', 'Ń': 'n', 'Ņ': 'n', 'Ň': 'n', 'Ŋ': 'n',
      // s variants
      'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's',
      'Ś': 's', 'Ŝ': 's', 'Ş': 's', 'Š': 's', 'Ș': 's',
      // z variants
      'ź': 'z', 'ż': 'z', 'ž': 'z',
      'Ź': 'z', 'Ż': 'z', 'Ž': 'z',
      // d variants
      'đ': 'd', 'ď': 'd', 'ð': 'd',
      'Đ': 'd', 'Ď': 'd', 'Ð': 'd',
      // g variants
      'ğ': 'g', 'ĝ': 'g', 'ġ': 'g', 'ģ': 'g',
      'Ğ': 'g', 'Ĝ': 'g', 'Ġ': 'g', 'Ģ': 'g',
      // l variants
      'ł': 'l', 'ľ': 'l', 'ļ': 'l', 'ŀ': 'l',
      'Ł': 'l', 'Ľ': 'l', 'Ļ': 'l', 'Ŀ': 'l',
      // r variants
      'ř': 'r', 'ŕ': 'r', 'ŗ': 'r',
      'Ř': 'r', 'Ŕ': 'r', 'Ŗ': 'r',
      // t variants
      'ţ': 't', 'ť': 't', 'ț': 't',
      'Ţ': 't', 'Ť': 't', 'Ț': 't',
      // h variants
      'ħ': 'h', 'ĥ': 'h',
      'Ħ': 'h', 'Ĥ': 'h',
    };
    
    String result = text;
    diacriticsMap.forEach((accented, base) {
      result = result.replaceAll(accented, base);
    });
    return result;
  }

  /// Normalize text by removing punctuation (like .!?,), converting to lowercase, 
  /// removing diacritics (accented characters to base letters), and trimming
  /// Keeps hyphens and apostrophes as normal characters
  String _normalizeText(String text) {
    return _removeDiacritics(
      text
          .toLowerCase()
          .replaceAll(RegExp(r'[\.!?,]'), '') // Remove punctuation (.!?,)
          .trim()
    );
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
      final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  void _handleTextChange(String value) {
    if (_hasAnswered || _waitingForAudio || _currentBlankIndex >= _blankIndices.length) return;

    // Ignore empty values (happens when controller is cleared programmatically)
    if (value.isEmpty && _previousInputLength == 0) {
      return;
    }

    // Detect backspace (input length decreased)
    final isBackspace = value.length < _previousInputLength && value.isNotEmpty;
    final wasBackspaceToEmpty = value.isEmpty && _previousInputLength > 0;
    
    if (wasBackspaceToEmpty) {
      // Handle backspace that cleared the field
      if (_blankInputs[_currentBlankIndex].isNotEmpty) {
        setState(() {
          _blankInputs[_currentBlankIndex] = _blankInputs[_currentBlankIndex].substring(
            0,
            _blankInputs[_currentBlankIndex].length - 1
          );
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
      // Handle backspace (partial deletion)
      if (_blankInputs[_currentBlankIndex].isNotEmpty) {
        setState(() {
          _blankInputs[_currentBlankIndex] = _blankInputs[_currentBlankIndex].substring(
            0,
            _blankInputs[_currentBlankIndex].length - 1
          );
          _isCorrect[_currentBlankIndex] = false;
        });
      }
      _previousInputLength = value.length;
      return;
    }

    // Limit input to the length of the expected word
    final wordIndex = _blankIndices[_currentBlankIndex];
    final expectedWord = _allWords[wordIndex];
    final maxLength = expectedWord.length;
    
    // Only keep characters up to maxLength
    final limitedValue = value.length > maxLength ? value.substring(0, maxLength) : value;
    
    // Update input (no real-time evaluation)
    setState(() {
      _blankInputs[_currentBlankIndex] = limitedValue;
    });

    _previousInputLength = limitedValue.length;

    // Check if word is complete (reached max length) and move to next blank
    // Move to next blank when input reaches the expected word's character length
    final isWordComplete = limitedValue.length >= maxLength;

    // If word is complete, move to next blank (but don't evaluate correctness yet)
    if (isWordComplete) {
      if (_currentBlankIndex < _blankIndices.length - 1) {
        // Move to next blank
        Future.delayed(const Duration(milliseconds: 50), () {
          if (mounted && !_hasAnswered && !_waitingForAudio) {
            _inputController?.clear();
            _previousInputLength = 0;
            setState(() {
              // Move to next blank
              _currentBlankIndex++;
            });
            _inputFocusNode?.requestFocus();
          }
        });
      } else {
        // Last word is complete, unfocus to remove grey styling
        Future.delayed(const Duration(milliseconds: 50), () {
          if (mounted && !_hasAnswered && !_waitingForAudio) {
            _inputFocusNode?.unfocus();
          }
        });
      }
    }
  }

  void _handleComplete() {
    if (_hasAnswered || _waitingForAudio) return;

    setState(() {
      _isComplete = true;
      _hasAnswered = true;
      _waitingForAudio = true;
    });

    // Determine outcome
    ExerciseOutcome outcome;
    if (_hasRedLetters) {
      outcome = ExerciseOutcome.failed;
    } else if (_hintCount > 0) {
      outcome = ExerciseOutcome.neededHints;
    } else {
      outcome = ExerciseOutcome.succeeded;
    }
    
    // Report completion
    if (widget.onExerciseComplete != null) {
      widget.onExerciseComplete!(
        widget.exercise,
        outcome,
        hintCount: _hintCount,
        failureReason: _hasRedLetters ? 'Red letters shown' : null,
      );
    }

    // Unfocus input field
    _inputFocusNode?.unfocus();

    // Audio will be played by LemmaAudioPlayer widget
    // onPlaybackComplete callback will handle moving to next card when audio finishes
    // Add a longer timeout fallback only in case audio fails to play or complete
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted && _isComplete && _waitingForAudio) {
        // Audio didn't complete within timeout, proceed anyway as fallback
        setState(() {
          _waitingForAudio = false;
        });
        widget.onComplete();
      }
    });
  }

  /// Handle tap on a blank word
  void _handleBlankTap(int blankIndex) {
    if (_hasAnswered || _waitingForAudio || blankIndex >= _blankIndices.length) return;

    // Reset the word when tapping on it
    setState(() {
      _currentBlankIndex = blankIndex;
      // Clear the input for this blank
      if (blankIndex < _blankInputs.length) {
        _blankInputs[blankIndex] = '';
      }
      // Reset correctness for this blank
      if (blankIndex < _isCorrect.length) {
        _isCorrect[blankIndex] = false;
      }
    });
    
    // Clear the input controller and focus the input field
    _inputController?.clear();
    _previousInputLength = 0;
    _inputFocusNode?.requestFocus();
  }

  /// Check if all blank words are filled (reached their max length)
  bool _areAllWordsFilled() {
    if (_blankIndices.isEmpty) return false;
    
    for (int i = 0; i < _blankIndices.length; i++) {
      final wordIndex = _blankIndices[i];
      final expectedWord = _allWords[wordIndex];
      final input = i < _blankInputs.length ? _blankInputs[i] : '';
      
      // Check if input has reached the expected word's character length
      if (input.length < expectedWord.length) {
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
        
        // Use normalized comparison to allow base letters (e.g., 'u' for 'ù', 'a' for 'à')
        final normalizedInput = _normalizeText(input);
        final normalizedExpected = _normalizeText(expectedWord);
        final isCorrect = normalizedInput == normalizedExpected && normalizedInput.length == normalizedExpected.length;
        
        _isCorrect[i] = isCorrect;
        
        // If word is incorrect, check if it will show any red letters
        if (!isCorrect) {
          // Check if any letter position would be red
          final expectedNormalized = _normalizeText(expectedWord);
          final inputNormalized = _normalizeText(input);
          
          // Check each letter position to see if any would be red
          for (int letterIndex = 0; letterIndex < inputNormalized.length; letterIndex++) {
            if (letterIndex >= expectedNormalized.length) {
              // Input is longer than expected - red letter
              _hasRedLetters = true;
              break;
            }
            
            final inputChar = inputNormalized[letterIndex];
            final expectedChar = expectedNormalized[letterIndex];
            
            // Green: letter in correct spot
            if (inputChar == expectedChar) {
              continue;
            }
            
            // Check if letter exists in the expected word
            if (!expectedNormalized.contains(inputChar)) {
              // Letter doesn't exist - red letter
              _hasRedLetters = true;
              break;
            }
            
            // Letter exists but in wrong position - check if it would be red
            // (i.e., if there are no more available slots for this letter)
            final greenPositions = <int>{};
            for (int j = 0; j < inputNormalized.length && j < expectedNormalized.length; j++) {
              if (inputNormalized[j] == expectedNormalized[j]) {
                greenPositions.add(j);
              }
            }
            
            // Count available orange slots for this letter (excluding green positions)
            int availableForOrange = 0;
            for (int j = 0; j < expectedNormalized.length; j++) {
              if (expectedNormalized[j] == inputChar && !greenPositions.contains(j)) {
                availableForOrange++;
              }
            }
            
            // Count orange slots used before current position
            int orangeUsedBefore = 0;
            for (int j = 0; j < letterIndex && j < inputNormalized.length; j++) {
              if (inputNormalized[j] == inputChar && !greenPositions.contains(j)) {
                orangeUsedBefore++;
              }
            }
            
            // If there are no more available orange slots, this letter would be red
            if (orangeUsedBefore >= availableForOrange) {
              _hasRedLetters = true;
              break;
            }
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
    final input = blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';
    
    final expectedNormalized = _normalizeText(expectedWord);
    final inputNormalized = _normalizeText(input);
    
    if (letterIndex >= inputNormalized.length || letterIndex >= expectedNormalized.length) {
      return Colors.red;
    }
    
    final inputChar = inputNormalized[letterIndex];
    final expectedChar = expectedNormalized[letterIndex];
    
    // Green: letter in correct spot
    if (inputChar == expectedChar) {
      return Colors.green;
    }
    
    // Check if letter exists in the expected word
    if (!expectedNormalized.contains(inputChar)) {
      // Track red letter
      if (!_hasRedLetters) {
        setState(() {
          _hasRedLetters = true;
        });
      }
      return Colors.red;
    }
    
    // Orange: letter is present in word but in wrong position
    // Mark greens first, then assign orange to remaining letters
    final greenPositions = <int>{};
    for (int i = 0; i < inputNormalized.length && i < expectedNormalized.length; i++) {
      if (inputNormalized[i] == expectedNormalized[i]) {
        greenPositions.add(i);
      }
    }
    
    // Count available orange slots for this letter (excluding green positions)
    int availableForOrange = 0;
    for (int i = 0; i < expectedNormalized.length; i++) {
      if (expectedNormalized[i] == inputChar && !greenPositions.contains(i)) {
        availableForOrange++;
      }
    }
    
    // Count orange slots used before current position
    int orangeUsedBefore = 0;
    for (int i = 0; i < letterIndex && i < inputNormalized.length; i++) {
      if (inputNormalized[i] == inputChar && !greenPositions.contains(i)) {
        orangeUsedBefore++;
      }
    }
    
    // If there are still available orange slots, this letter should be orange
    if (orangeUsedBefore < availableForOrange) {
      return Colors.orange;
    }
    
    // Otherwise, this letter occurrence exceeds what's available, so it's red
    // Track red letter
    if (!_hasRedLetters) {
      setState(() {
        _hasRedLetters = true;
      });
    }
    return Colors.red;
  }

  /// Build a RichText widget for a completed word with colored letters
  /// Only shows colors when word is fully typed (same number of letters)
  Widget _buildColoredWord(int blankIndex) {
    if (blankIndex >= _blankIndices.length) return const SizedBox.shrink();
    
    final wordIndex = _blankIndices[blankIndex];
    final expectedWord = _allWords[wordIndex];
    final punctuation = wordIndex < _wordPunctuation.length ? _wordPunctuation[wordIndex] : '';
    final input = blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';
    final isWordCorrect = blankIndex < _isCorrect.length ? _isCorrect[blankIndex] : false;
    final isCurrentBlank = blankIndex == _currentBlankIndex;
    
    // Create base style once - use exact same style for all cases
    final baseTextStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.bold,
      letterSpacing: 1,
    ) ?? const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1);
    
    // Build the widget
    Widget wordWidget;
    
    // Use normalized lengths to determine if word is complete
    // This allows base letters (e.g., 'u' for 'ù') to be considered complete
    final normalizedExpected = _normalizeText(expectedWord);
    final normalizedInput = _normalizeText(input);
    final isFullyTyped = normalizedInput.length == normalizedExpected.length;
    
    // Only show colors when evaluation has occurred and word is fully typed
    if (!_isEvaluated || !isFullyTyped) {
      // Not fully typed yet or not evaluated, show normal display with underscores
      // Show actual input characters, then underscores for remaining normalized positions
      final spans = <TextSpan>[];
      
      // Show all input characters as typed
      for (int i = 0; i < input.length; i++) {
        // Determine color: green if evaluated and correct, otherwise normal color
        // Don't use grey for completed words that aren't currently focused
        final isWordFilled = input.length >= expectedWord.length;
        spans.add(TextSpan(
          text: input[i],
          style: baseTextStyle.copyWith(
            color: (_isEvaluated && isWordCorrect)
                ? Colors.green
                : (isCurrentBlank && !isWordFilled
                    ? Colors.grey[800] // Dark gray for focused incomplete word
                    : Theme.of(context).colorScheme.onSurface), // Normal color for completed or unfocused words
          ),
        ));
      }
      
      // Show underscores for remaining normalized positions
      final remainingChars = normalizedExpected.length - normalizedInput.length;
      for (int i = 0; i < remainingChars; i++) {
        spans.add(TextSpan(
          text: '_',
          style: baseTextStyle.copyWith(
            color: isCurrentBlank
                ? Colors.grey[800] // Dark gray for focused
                : Colors.grey[800], // Light gray for unfocused
            fontWeight: isCurrentBlank
                ? FontWeight.w500 // Thicker for focused
                : FontWeight.w200, // Thin (1px equivalent) for unfocused
          ),
        ));
      }
      wordWidget = DefaultTextStyle(
        style: baseTextStyle,
        child: Text.rich(
          TextSpan(children: spans),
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
        final displayLength = normalizedInput.length; // Use normalized length for display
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
    
    // Make the word tappable and include punctuation after it
    return GestureDetector(
      onTap: () => _handleBlankTap(blankIndex),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          wordWidget,
          if (punctuation.isNotEmpty)
            Text(
              punctuation,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Safeguard: Ensure state is reset if exercise concept changed
    final currentConceptId = _getConceptId(widget.exercise.concept);
    if (currentConceptId != _exerciseConceptId) {
      // Exercise changed, reset state synchronously (without setState during build)
      _exerciseConceptId = currentConceptId;
      _initializeWords();
      _isComplete = false;
      _hasAnswered = false;
      _waitingForAudio = false;
      _hasStartedTracking = false;
      _hintCount = 0;
      _hasRedLetters = false;
      _isEvaluated = false;
      // Schedule setState for next frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {});
          _startTracking();
        }
      });
    } else {
      // Ensure tracking is started
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _startTracking();
        }
      });
    }
    
    // Get the exercise concept
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma = exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma = exerciseConcept['native_lemma'] as Map<String, dynamic>?;
    
    if (imageUrl == null || imageUrl.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported,
              size: 64,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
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
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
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
    final learningLanguageCode = (learningLemma['language_code'] as String? ?? '').toLowerCase();

    return Shortcuts(
      shortcuts: {
        if (!_hasAnswered && !_waitingForAudio && _areAllWordsFilled())
          const SingleActivator(LogicalKeyboardKey.enter): _NextButtonIntent(),
      },
      child: Actions(
        actions: {
          _NextButtonIntent: CallbackAction<_NextButtonIntent>(
            onInvoke: (_) {
              // Evaluate all words first
              _evaluateAllWords();
              // Then handle completion
              _handleComplete();
              return null;
            },
          ),
        },
        child: Stack(
          children: [
            SingleChildScrollView(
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
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.broken_image,
                                size: 64,
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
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
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),

              const SizedBox(height: 16),

              // Learning language phrase with underscores
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 48.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Build phrase with words and underscores
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      alignment: WrapAlignment.center,
                      children: List.generate(_allWords.length, (index) {
                        final isBlank = _blankIndices.contains(index);
                        final blankIndex = isBlank ? _blankIndices.indexOf(index) : -1;
                        final punctuation = index < _wordPunctuation.length ? _wordPunctuation[index] : '';

                        if (isBlank && blankIndex >= 0) {
                          // Show blank word - _buildColoredWord handles both incomplete and complete cases
                          return _buildColoredWord(blankIndex);
                        } else {
                          // Show word as text with punctuation
                          return Text(
                            _allWords[index] + punctuation,
                            style: Theme.of(context).textTheme.bodyLarge,
                          );
                        }
                      }),
                    ),
                    // Hidden TextField to capture input
                    if (!_hasAnswered && !_waitingForAudio && _inputController != null && _inputFocusNode != null)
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
                            if (_areAllWordsFilled() && !_hasAnswered && !_waitingForAudio) {
                              // Evaluate all words first
                              _evaluateAllWords();
                              // Then handle completion
                              _handleComplete();
                            }
                          },
                          inputFormatters: [
                            _LettersHyphenApostropheInputFormatter(),
                          ],
                          style: const TextStyle(color: Colors.transparent),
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
            // Hidden audio player for autoplay
            if (learningLemmaId != null && _isComplete && _hasAnswered && _waitingForAudio)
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
                      widget.onComplete();
                    }
                  },
                ),
              ),
            // Next button - Bottom Right (only show when all words are filled)
            if (!_hasAnswered && !_waitingForAudio && _areAllWordsFilled())
              Positioned(
                right: 16,
                bottom: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Material(
                      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(28),
                      elevation: 4,
                      shadowColor: Colors.black.withValues(alpha: 0.2),
                      child: InkWell(
                        onTap: () {
                          // Evaluate all words first
                          _evaluateAllWords();
                          // Then handle completion
                          _handleComplete();
                        },
                        borderRadius: BorderRadius.circular(28),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Next',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface,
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

