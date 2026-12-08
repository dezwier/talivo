import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_evaluation_phrase.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helper.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/lesson_exercise_base.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/typed_exercise_content.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';

part 'cloze_free_exercise_widget_content.dart';

/// Widget that displays a Cloze Free Exercise.
/// User types the full sentence in one text field; on Next: evaluate, show user vs correct, autoplay audio, then auto-advance.
class ClozeFreeExerciseWidget extends LessonExerciseWidget {
  const ClozeFreeExerciseWidget({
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
  State<ClozeFreeExerciseWidget> createState() =>
      _ClozeFreeExerciseWidgetState();
}

class _ClozeFreeExerciseWidgetState extends State<ClozeFreeExerciseWidget>
    with
        LessonExerciseStateMixin<ClozeFreeExerciseWidget>,
        TypedExerciseStateMixin<ClozeFreeExerciseWidget> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  @override
  FocusNode get exerciseFocusNode => _inputFocusNode;

  @override
  Object? conceptKey(Map<String, dynamic> concept) => concept.conceptId;

  @override
  void initState() {
    super.initState();
    _inputFocusNode.addListener(_handleInputFocusChange);
    resetExerciseState();
    startTracking();
    focusInputAfterFrame();
  }

  @override
  void didUpdateWidget(ClozeFreeExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (exerciseChanged(oldWidget)) {
      resetExerciseState();
      startTracking();
      focusInputAfterFrame();
    }
  }

  @override
  void dispose() {
    _inputFocusNode.removeListener(_handleInputFocusChange);
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _handleInputFocusChange() {
    if (!_inputFocusNode.hasFocus) return;
    // No programmatic scrolling here: keep keyboard/focus transitions paint-safe.
  }

  @override
  void initializeExercise() {
    final learningLemma =
        widget.exercise.concept['learning_lemma'] as Map<String, dynamic>?;
    originalPhrase = (learningLemma?['translation'] as String? ?? '').trim();
  }

  bool _computeHasRedLetters(String userText) {
    final normalizedUser = normalizeClozeText(userText);
    final normalizedExpected = normalizeClozeText(originalPhrase.trim());
    return normalizedUser != normalizedExpected;
  }

  void _handleHint() {
    if (!canInteract) return;

    final corrected = clozeHintReplaceFirstDifference(
      _inputController.text,
      originalPhrase,
    );
    if (corrected == _inputController.text) return;

    setState(() {
      recordHint();
      _inputController.text = corrected;
      _inputController.selection =
          TextSelection.collapsed(offset: corrected.length);
    });
    _inputFocusNode.requestFocus();
  }

  void _handleSkip() {
    if (!canInteract) return;
    if (!isEvaluated) {
      _evaluateAndComplete(forceFailure: true);
      return;
    }
    setState(() {
      wasSkipped = true;
      hasRedLetters = true;
    });
  }

  void _evaluateAndComplete({bool forceFailure = false}) {
    if (isEvaluated || !canInteract) return;

    final userText = _inputController.text.trim();
    final answerHasRedLetters =
        forceFailure ? true : _computeHasRedLetters(userText);

    _inputFocusNode.unfocus();

    setState(() {
      isEvaluated = true;
      hasRedLetters = answerHasRedLetters;
      hasAnswered = true;
      if (forceFailure) {
        wasSkipped = true;
      }
    });

    startAnswerFeedback();
  }

  void _handleExerciseInputChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => _buildClozeFreeExerciseBody(context);
}
