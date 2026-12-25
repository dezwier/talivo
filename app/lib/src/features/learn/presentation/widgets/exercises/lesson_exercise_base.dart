import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helper.dart';

/// An exercise on one concept's image and phrase (Close, Cloze free, Scaffold from image).
abstract class LessonExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;

  /// Answered right in an exercise without its own Next (scaffold): the lesson offers Next.
  final VoidCallback? onAnswered;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  const LessonExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onAnswered,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onLemmaAudioBackfilled,
  });
}

/// Reports the exercise start once per exercise and resolves its image URL.
mixin LessonExerciseStateMixin<W extends LessonExerciseWidget> on State<W> {
  bool hasStartedTracking = false;

  void startTracking() {
    if (!hasStartedTracking && widget.onExerciseStart != null) {
      hasStartedTracking = true;
      widget.onExerciseStart!(widget.exercise);
    }
  }

  /// Full image URL: absolute URLs as they are, others under the API base URL.
  String? exerciseImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl =
        imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }
}

/// State of an exercise where the learner types the phrase (or its blanks):
/// Enter evaluates and reports the outcome, the lemma audio plays, then Next moves on.
mixin TypedExerciseStateMixin<W extends LessonExerciseWidget>
    on LessonExerciseStateMixin<W> {
  String originalPhrase = '';
  bool hasAnswered = false;

  /// Updates without [setState] when autoplay finishes so the evaluation card is not rebuilt
  /// (avoids [DictionaryItemWidget] face re-measure / [AnimatedSize] jump).
  final ValueNotifier<bool> waitingForAudio = ValueNotifier<bool>(false);
  int hintCount = 0;
  bool hasRedLetters = false;
  bool isEvaluated = false;
  bool outcomeReported = false;
  bool hintUsed = false;
  bool wasSkipped = false;
  bool markAsCorrectOverride = false;

  /// True while the input-phase card shows its physical back face (reveal).
  bool inputCardPhysicalBackFaceVisible = false;

  /// Focus of the typing field, when there is one.
  FocusNode? get exerciseFocusNode;

  /// Reads the exercise's phrase; runs on every reset, before the flags clear.
  void initializeExercise();

  /// Concept identity compared in [exerciseChanged].
  Object? conceptKey(Map<String, dynamic> concept) => concept.conceptIdAsInt;

  /// Neither answered nor waiting for the audio.
  bool get canInteract => !hasAnswered && !waitingForAudio.value;

  static dynamic _learningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  /// Whether [oldWidget] showed another exercise, concept or learning script.
  bool exerciseChanged(W oldWidget) =>
      oldWidget.exercise.id != widget.exercise.id ||
      conceptKey(oldWidget.exercise.concept) !=
          conceptKey(widget.exercise.concept) ||
      _learningScriptIdentity(oldWidget.exercise.concept) !=
          _learningScriptIdentity(widget.exercise.concept);

  void resetExerciseState() {
    initializeExercise();
    final imageUrl = widget.exercise.concept['image_url'] as String?;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      unawaited(ConceptImageCache.getImageBytes(imageUrl));
    }
    void clear() {
      hasAnswered = false;
      waitingForAudio.value = false;
      hasStartedTracking = false;
      hintCount = 0;
      hasRedLetters = false;
      isEvaluated = false;
      outcomeReported = false;
      hintUsed = false;
      wasSkipped = false;
      markAsCorrectOverride = false;
      inputCardPhysicalBackFaceVisible = false;
    }

    if (mounted) {
      setState(clear);
    } else {
      clear();
    }
  }

  @override
  void dispose() {
    waitingForAudio.dispose();
    super.dispose();
  }

  /// Focuses the typing field after this frame, unless answered meanwhile.
  void focusInputAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !canInteract) return;
      exerciseFocusNode?.requestFocus();
    });
  }

  /// Tracks flip state and restores IME focus when the user returns to the input face.
  void onExerciseCardPhysicalBackVisibility(bool physicalBackVisible) {
    if (inputCardPhysicalBackFaceVisible != physicalBackVisible) {
      setState(() {
        inputCardPhysicalBackFaceVisible = physicalBackVisible;
      });
    }
    if (physicalBackVisible) return;
    if (!canInteract) return;
    focusInputAfterFrame();
  }

  bool get isEffectiveFailureAttempt => isClozeEffectiveFailureAttempt(
        markAsCorrectOverride: markAsCorrectOverride,
        wasSkipped: wasSkipped,
        hasRedLetters: hasRedLetters,
      );

  ExerciseOutcome resolveOutcome() => resolveClozeExerciseOutcome(
        markAsCorrectOverride: markAsCorrectOverride,
        wasSkipped: wasSkipped,
        hasRedLetters: hasRedLetters,
        hintUsed: hintUsed,
      );

  String? failureReason() {
    if (wasSkipped) return 'Skipped';
    if (hintUsed) return 'Hint used';
    if (hasRedLetters) return 'Red letters shown';
    return null;
  }

  /// Right after evaluation: plays the right or wrong sound (not for a skip),
  /// reports the outcome at once (a failure too: Previous before Next must not
  /// lose it) and waits for the lemma audio (5 s at most).
  void startAnswerFeedback() {
    if (!waitingForAudio.value) {
      waitingForAudio.value = true;
    }
    final resolvedOutcome = resolveOutcome();
    if (!wasSkipped) {
      unawaited(AnswerSounds.play(
        correct: resolvedOutcome != ExerciseOutcome.failed,
      ));
    }
    reportOutcome();
    Future.delayed(const Duration(seconds: 5), endAudioWait);
  }

  /// Reports the current outcome. Reported again after Mark as correct: the
  /// lesson replaces this attempt's answer, not adds one.
  void reportOutcome() {
    final callback = widget.onExerciseComplete;
    if (callback == null) return;
    final resolvedOutcome = resolveOutcome();
    outcomeReported = true;
    callback(
      widget.exercise,
      resolvedOutcome,
      hintCount: hintCount,
      failureReason:
          resolvedOutcome == ExerciseOutcome.failed ? failureReason() : null,
    );
  }

  /// Ends the wait for the lemma audio (playback done or timed out).
  void endAudioWait() {
    if (mounted && hasAnswered && waitingForAudio.value) {
      waitingForAudio.value = false;
    }
  }

  /// Next after the audio: reports the outcome if not yet done and moves on.
  void handleSecondNext() {
    if (!hasAnswered || waitingForAudio.value) return;
    if (!outcomeReported) reportOutcome();
    widget.onComplete();
  }

  /// Mark as correct (or undo it): the answer already reported changes with it.
  void setMarkAsCorrectOverride(bool value) {
    setState(() {
      markAsCorrectOverride = value;
    });
    if (outcomeReported) reportOutcome();
  }

  /// Records a hint: counted, and the answer needs evaluating again.
  void recordHint() {
    hintUsed = true;
    hintCount++;
    isEvaluated = false;
  }
}
