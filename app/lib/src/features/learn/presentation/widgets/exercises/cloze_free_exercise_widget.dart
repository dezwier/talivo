import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/turnable_y_axis_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:provider/provider.dart';

part 'cloze_free_exercise_widget_content.dart';

/// Intent for Next button action
class _ClozeFreeNextButtonIntent extends Intent {
  const _ClozeFreeNextButtonIntent();
}

class _ClozeFreeSkipButtonIntent extends Intent {
  const _ClozeFreeSkipButtonIntent();
}

class _ClozeFreeHintButtonIntent extends Intent {
  const _ClozeFreeHintButtonIntent();
}

/// Widget that displays a Cloze Free Exercise.
/// User types the full sentence in one text field; on Next: evaluate, show user vs correct, autoplay audio, then auto-advance.
class ClozeFreeExerciseWidget extends StatefulWidget {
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

  const ClozeFreeExerciseWidget({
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
  State<ClozeFreeExerciseWidget> createState() =>
      _ClozeFreeExerciseWidgetState();
}

class _ClozeFreeExerciseWidgetState extends State<ClozeFreeExerciseWidget>
    with WidgetsBindingObserver {
  String _originalPhrase = '';
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _textFieldKey = GlobalKey();
  bool _hasAnswered = false;

  /// Updates without [setState] when autoplay finishes so the evaluation card is not rebuilt.
  final ValueNotifier<bool> _waitingForAudio = ValueNotifier<bool>(false);
  bool _isEvaluated = false;
  bool _hasRedLetters = false;
  bool _hasStartedTracking = false;
  bool _outcomeReported = false;
  int _hintCount = 0;
  bool _hintUsed = false;
  bool _wasSkipped = false;
  bool _markAsCorrectOverride = false;

  dynamic _getLearningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inputFocusNode.addListener(_handleInputFocusChange);
    _resetState();
    _startTracking();
  }

  @override
  void didUpdateWidget(ClozeFreeExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldConceptId = oldWidget.exercise.concept.conceptId;
    final newConceptId = widget.exercise.concept.conceptId;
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
    WidgetsBinding.instance.removeObserver(this);
    _inputFocusNode.removeListener(_handleInputFocusChange);
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    _waitingForAudio.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (_inputFocusNode.hasFocus) {
      _ensureInputFieldVisible();
    }
  }

  void _handleInputFocusChange() {
    if (_inputFocusNode.hasFocus) {
      _ensureInputFieldVisible();
    }
  }

  void _ensureInputFieldVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inputFocusNode.hasFocus) return;
      _scrollToBottomForKeyboard();
    });
  }

  void _scrollToBottomForKeyboard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inputFocusNode.hasFocus || !_scrollController.hasClients) {
        return;
      }
      final target = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(target);
    });
  }

  void _resetState() {
    _initializePhrase();
    final imageUrl = widget.exercise.concept['image_url'] as String?;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      unawaited(ConceptImageCache.getImageBytes(imageUrl));
    }
    if (mounted) {
      setState(() {
        _hasAnswered = false;
        _waitingForAudio.value = false;
        _hasStartedTracking = false;
        _isEvaluated = false;
        _hasRedLetters = false;
        _outcomeReported = false;
        _hintCount = 0;
        _hintUsed = false;
        _wasSkipped = false;
        _markAsCorrectOverride = false;
      });
    } else {
      _hasAnswered = false;
      _waitingForAudio.value = false;
      _hasStartedTracking = false;
      _isEvaluated = false;
      _hasRedLetters = false;
      _outcomeReported = false;
      _hintCount = 0;
      _hintUsed = false;
      _wasSkipped = false;
      _markAsCorrectOverride = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasAnswered || _waitingForAudio.value) return;
      _inputFocusNode.requestFocus();
      _scrollToBottomForKeyboard();
    });
  }

  void _initializePhrase() {
    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    if (learningLemma == null) {
      _originalPhrase = '';
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    _originalPhrase = phrase.trim();
  }

  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl =
        imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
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

  bool _computeHasRedLetters(String userText) {
    final expectedText = _originalPhrase.trim();
    final normalizedUser = normalizeClozeText(userText);
    final normalizedExpected = normalizeClozeText(expectedText);
    return normalizedUser != normalizedExpected;
  }

  void _handleHint() {
    if (_hasAnswered || _waitingForAudio.value) return;

    final expectedChars = _originalPhrase.characters.toList();
    final inputChars = _inputController.text.characters.toList();
    final compareLength = expectedChars.length > inputChars.length
        ? expectedChars.length
        : inputChars.length;
    int? fixIndex;
    String replacement = '';
    for (int i = 0; i < compareLength; i++) {
      final expected = i < expectedChars.length ? expectedChars[i] : '';
      final actual = i < inputChars.length ? inputChars[i] : '';
      if (normalizeClozeText(actual) != normalizeClozeText(expected)) {
        fixIndex = i;
        replacement = expected;
        break;
      }
    }

    if (fixIndex == null) return;

    final updatedChars = List<String>.from(inputChars);
    if (fixIndex < updatedChars.length) {
      updatedChars[fixIndex] = replacement;
    } else if (replacement.isNotEmpty) {
      updatedChars.add(replacement);
    }

    final corrected = updatedChars.join();
    setState(() {
      _hintUsed = true;
      _hintCount++;
      _isEvaluated = false;
      _inputController.text = corrected;
      _inputController.selection =
          TextSelection.collapsed(offset: corrected.length);
    });
    _inputFocusNode.requestFocus();
  }

  void _handleSkip() {
    if (_hasAnswered || _waitingForAudio.value) return;
    if (!_isEvaluated) {
      _evaluateAndComplete(forceFailure: true);
      return;
    }
    setState(() {
      _wasSkipped = true;
      _hasRedLetters = true;
    });
    _handleComplete();
  }

  void _evaluateAndComplete({bool forceFailure = false}) {
    if (_isEvaluated || _hasAnswered || _waitingForAudio.value) return;

    final userText = _inputController.text.trim();
    final hasRedLetters = forceFailure ? true : _computeHasRedLetters(userText);

    setState(() {
      _isEvaluated = true;
      _hasRedLetters = hasRedLetters;
      if (forceFailure) {
        _wasSkipped = true;
      }
    });

    _handleComplete();
  }

  void _handleComplete() {
    if (_hasAnswered || _waitingForAudio.value) return;

    setState(() {
      _hasAnswered = true;
      _waitingForAudio.value = true;
    });

    final resolvedOutcome = _resolveOutcome();
    if (resolvedOutcome == ExerciseOutcome.succeeded) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        resolvedOutcome,
        hintCount: _hintCount,
      );
    }

    _inputFocusNode.unfocus();

    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && _hasAnswered && _waitingForAudio.value) {
        _waitingForAudio.value = false;
      }
    });
  }

  void _handleSecondNext() {
    if (!_hasAnswered || _waitingForAudio.value) return;
    if (!_outcomeReported) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        _resolveOutcome(),
        hintCount: _hintCount,
        failureReason: _failureReason(),
      );
    }
    widget.onComplete();
  }

  void _handleExerciseInputChanged() {
    setState(() {});
  }

  void _setMarkAsCorrectOverride(bool value) {
    setState(() {
      _markAsCorrectOverride = value;
    });
  }

  @override
  Widget build(BuildContext context) => _buildClozeFreeExerciseBody(context);
}
