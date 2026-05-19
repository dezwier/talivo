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
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_fallback_turnable_exercise_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_unavailable_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';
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

class _ClozeFreeExerciseWidgetState extends State<ClozeFreeExerciseWidget> {
  String _originalPhrase = '';
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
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

  /// True while the input-phase card shows its physical back face (reveal).
  bool _inputCardPhysicalBackFaceVisible = false;

  dynamic _getLearningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  void _scheduleExerciseInputFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasAnswered || _waitingForAudio.value) return;
      _inputFocusNode.requestFocus();
    });
  }

  void _onExerciseCardPhysicalBackVisibility(bool physicalBackVisible) {
    if (_inputCardPhysicalBackFaceVisible != physicalBackVisible) {
      setState(() {
        _inputCardPhysicalBackFaceVisible = physicalBackVisible;
      });
    }
    if (physicalBackVisible) return;
    if (_hasAnswered || _waitingForAudio.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasAnswered || _waitingForAudio.value) return;
      _inputFocusNode.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    _inputFocusNode.addListener(_handleInputFocusChange);
    _resetState();
    _startTracking();
    _scheduleExerciseInputFocus();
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
      _scheduleExerciseInputFocus();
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
    _inputFocusNode.removeListener(_handleInputFocusChange);
    _inputController.dispose();
    _inputFocusNode.dispose();
    _waitingForAudio.dispose();
    super.dispose();
  }

  void _handleInputFocusChange() {
    if (!_inputFocusNode.hasFocus) return;
    // No programmatic scrolling here: keep keyboard/focus transitions paint-safe.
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
        _inputCardPhysicalBackFaceVisible = false;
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
      _inputCardPhysicalBackFaceVisible = false;
    }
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
      return scriptName;
    }
    final scriptCode = (learningLemma['script_code'] as String?)?.trim();
    if (scriptCode == null || scriptCode.isEmpty) return null;
    return _humanizeScriptCode(scriptCode);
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

  bool get _isEffectiveFailureAttempt => isClozeEffectiveFailureAttempt(
        markAsCorrectOverride: _markAsCorrectOverride,
        wasSkipped: _wasSkipped,
        hasRedLetters: _hasRedLetters,
      );

  ExerciseOutcome _resolveOutcome() => resolveClozeExerciseOutcome(
        markAsCorrectOverride: _markAsCorrectOverride,
        wasSkipped: _wasSkipped,
        hasRedLetters: _hasRedLetters,
        hintUsed: _hintUsed,
      );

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

    final corrected = clozeHintReplaceFirstDifference(
      _inputController.text,
      _originalPhrase,
    );
    if (corrected == _inputController.text) return;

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
    if (resolvedOutcome == ExerciseOutcome.succeeded ||
        resolvedOutcome == ExerciseOutcome.neededHints) {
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
      final resolvedOutcome = _resolveOutcome();
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        resolvedOutcome,
        hintCount: _hintCount,
        failureReason: resolvedOutcome == ExerciseOutcome.failed
            ? _failureReason()
            : null,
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
