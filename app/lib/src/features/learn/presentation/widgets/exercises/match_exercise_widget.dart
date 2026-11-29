import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/concept_content_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/selectable_concept_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_state_helper.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_surfaces.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// Parameterized match exercise covering all six prompt/option layouts.
class MatchExerciseWidget extends StatefulWidget {
  final MatchExerciseLayout layout;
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
  final ValueChanged<bool>? onCanSubmitChanged;

  const MatchExerciseWidget({
    super.key,
    required this.layout,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onLemmaAudioBackfilled,
    this.onCanSubmitChanged,
  });

  @override
  State<MatchExerciseWidget> createState() => MatchExerciseWidgetState();
}

class MatchExerciseWidgetState extends State<MatchExerciseWidget> {
  int? _selectedIndex;
  bool _isCorrect = false;
  bool _hasAnswered = false;
  bool _waitingForAudio = false;
  List<Map<String, dynamic>> _allConcepts = [];
  Object? _exerciseConceptId;
  bool _hasAutoPlayed = false;
  bool _hasStartedTracking = false;
  bool _hasWrongSelection = false;

  MatchExerciseSpec get _spec => MatchExerciseSpec.of(widget.layout);

  bool get _canSubmitAnswer => _selectedIndex != null && !_hasAnswered;

  /// Option filters (image, description) can remove the card being asked
  /// while leaving other cards in the lesson. Those layouts have no Next
  /// button, so a missing correct choice would trap the learner.
  bool get _correctAnswerIsSelectable => _allConcepts.any(
        (concept) => exerciseIdsEqual(concept.conceptId, _exerciseConceptId),
      );

  Widget _missingCorrectOptionSkip() {
    final spec = _spec;
    return MatchExerciseSkipView(
      icon: spec.emptyOptionsIcon,
      message: 'No matching choice for this card',
      onSkip: widget.onComplete,
    );
  }

  void _notifyCanSubmitChanged() {
    widget.onCanSubmitChanged?.call(_canSubmitAnswer);
  }

  @override
  void initState() {
    super.initState();
    _resetState();
    _startTracking();
    if (!_spec.evaluateOnTap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _notifyCanSubmitChanged();
      });
    }
  }

  @override
  void didUpdateWidget(MatchExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (didExerciseIdentityChange(oldWidget.exercise, widget.exercise)) {
      _resetState();
      _startTracking();
    } else if (!identical(oldWidget.exercise, widget.exercise)) {
      _initializeConcepts();
      if (mounted) setState(() {});
    }
    if (_spec.trackAutoPlay) {
      if (widget.exercise.id != oldWidget.exercise.id) {
        _hasAutoPlayed = false;
      }
      if (widget.autoPlay && !oldWidget.autoPlay) {
        _hasAutoPlayed = false;
      }
    }
  }

  void _startTracking() {
    if (!_hasStartedTracking && widget.onExerciseStart != null) {
      _hasStartedTracking = true;
      widget.onExerciseStart!(widget.exercise);
    }
  }

  void _resetState() {
    _exerciseConceptId = widget.exercise.concept.conceptId;
    _initializeConcepts();
    _selectedIndex = null;
    _isCorrect = false;
    _hasAnswered = false;
    _waitingForAudio = false;
    _hasAutoPlayed = false;
    _hasStartedTracking = false;
    _hasWrongSelection = false;
    if (mounted) {
      setState(() {});
      _notifyCanSubmitChanged();
    }
  }

  void _initializeConcepts() {
    _allConcepts = extractAllExerciseConcepts(
      widget.exercise,
      predicate: _spec.optionPredicate,
    );
  }

  void _handleOptionTap(int index) {
    if (_hasAnswered) return;
    if (!_spec.evaluateOnTap) {
      setState(() => _selectedIndex = index);
      _notifyCanSubmitChanged();
      unawaited(_playAudioForButton(index));
      return;
    }
    _evaluate(index);
  }

  /// Called by the carousel Next button for [MatchExerciseLayout.imageAudio].
  bool checkAnswerIfNeeded() {
    if (_spec.evaluateOnTap || _selectedIndex == null || _hasAnswered) {
      return false;
    }
    _evaluate(_selectedIndex!);
    return true;
  }

  void _evaluate(int index) {
    final selectedConcept = _allConcepts[index];
    final isCorrect =
        exerciseIdsEqual(selectedConcept.conceptId, _exerciseConceptId);

    setState(() {
      _selectedIndex = index;
      _isCorrect = isCorrect;
      _hasAnswered = true;
      if (_spec.complete == MatchCompleteMode.waitForAudio) {
        _waitingForAudio = isCorrect;
      }
      if (!isCorrect) {
        _hasWrongSelection = true;
      }
    });
    _notifyCanSubmitChanged();

    if (isCorrect) {
      _reportOutcome();
      if (_spec.complete == MatchCompleteMode.waitForAudio) {
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted && _isCorrect && _waitingForAudio) {
            setState(() => _waitingForAudio = false);
            widget.onComplete();
          }
        });
      } else {
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (mounted && _isCorrect) {
            widget.onComplete();
          }
        });
      }
    } else {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && !_isCorrect) {
          setState(() {
            _selectedIndex = null;
            _hasAnswered = false;
          });
          _notifyCanSubmitChanged();
        }
      });
    }
  }

  void _reportOutcome() {
    final callback = widget.onExerciseComplete;
    if (callback == null) return;
    callback(
      widget.exercise,
      _hasWrongSelection ? ExerciseOutcome.failed : ExerciseOutcome.succeeded,
      failureReason: _hasWrongSelection ? 'Wrong answer selected first' : null,
    );
  }

  void _handleCorrectAnswerAudioComplete() {
    if (mounted && _isCorrect && _waitingForAudio) {
      setState(() => _waitingForAudio = false);
      widget.onComplete();
    }
  }

  Future<void> _playAudioForButton(int index) async {
    if (index < 0 || index >= _allConcepts.length) return;
    final learningLemma =
        _allConcepts[index]['learning_lemma'] as Map<String, dynamic>?;
    final lemmaId = learningLemma?['id'] as int?;
    if (lemmaId == null) return;
    if (LemmaAudioService.isLemmaCurrentlyPlaying(lemmaId)) return;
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
      // Silent failure — the audio button is one of many tappable options;
      // a snackbar would be noisy mid-exercise.
    }
  }

  @override
  Widget build(BuildContext context) {
    final skip = _skipView();
    if (skip != null) return skip;

    final shouldAutoPlay =
        _spec.trackAutoPlay && widget.autoPlay && !_hasAutoPlayed;
    if (shouldAutoPlay) {
      _hasAutoPlayed = true;
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPrompt(shouldAutoPlay),
          SizedBox(
              height: widget.layout == MatchExerciseLayout.audioImage ? 6 : 12),
          _buildOptions(),
          if (widget.layout == MatchExerciseLayout.imageAudio)
            _selectedAudioDescription(),
        ],
      ),
    );
  }

  Widget? _skipView() {
    final spec = _spec;
    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    switch (spec.skipSequence) {
      case MatchSkipSequence.optionsThenLemma:
        if (_allConcepts.isEmpty) {
          return MatchExerciseSkipView(
            icon: spec.emptyOptionsIcon,
            message: spec.emptyOptionsMessage,
            onSkip: widget.onComplete,
          );
        }
        if (learningLemma == null) {
          widget.onComplete();
          return const SizedBox.shrink();
        }
        if (!_correctAnswerIsSelectable) {
          return _missingCorrectOptionSkip();
        }
        return null;
      case MatchSkipSequence.lemmaDescriptionThenOptions:
        if (learningLemma == null) {
          widget.onComplete();
          return const SizedBox.shrink();
        }
        final description = normalizedDescriptionText(
          learningLemma['description'] as String?,
        );
        if (description == null || description.isEmpty) {
          return MatchExerciseSkipView(
            icon: spec.emptyPromptIcon!,
            message: spec.emptyPromptMessage!,
            onSkip: widget.onComplete,
          );
        }
        if (_allConcepts.isEmpty) {
          return MatchExerciseSkipView(
            icon: spec.emptyOptionsIcon,
            message: spec.emptyOptionsMessage,
            onSkip: widget.onComplete,
          );
        }
        if (!_correctAnswerIsSelectable) {
          return _missingCorrectOptionSkip();
        }
        return null;
      case MatchSkipSequence.imageThenOptions:
        final imageUrl =
            resolveAssetUrl(exerciseConcept['image_url'] as String?);
        if (imageUrl == null || imageUrl.isEmpty) {
          return MatchExerciseSkipView(
            icon: spec.emptyPromptIcon!,
            message: spec.emptyPromptMessage!,
            onSkip: widget.onComplete,
          );
        }
        if (_allConcepts.isEmpty) {
          return MatchExerciseSkipView(
            icon: spec.emptyOptionsIcon,
            message: spec.emptyOptionsMessage,
            onSkip: widget.onComplete,
          );
        }
        if (!_correctAnswerIsSelectable) {
          return _missingCorrectOptionSkip();
        }
        return null;
    }
  }

  Widget _buildPrompt(bool shouldAutoPlay) {
    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;
    final conceptId = exerciseConcept.conceptId;

    switch (_spec.prompt) {
      case MatchPromptKind.phraseCard:
        return ConceptContentCardWidget(
          learningLemma: learningLemma!,
          nativeLemma: nativeLemma,
          conceptId: conceptId,
          autoPlay: shouldAutoPlay,
          showDescription: false,
          sessionLearningLanguageCode: widget.learningLanguage,
        );
      case MatchPromptKind.fullCard:
        return ConceptContentCardWidget(
          learningLemma: learningLemma!,
          nativeLemma: nativeLemma,
          conceptId: conceptId,
          autoPlay: shouldAutoPlay,
          sessionLearningLanguageCode: widget.learningLanguage,
          alwaysShowVolumeIconForAudio: true,
          showGrammarBreakdown: false,
          useRamillasForTerm: true,
        );
      case MatchPromptKind.descriptionText:
        final description = normalizedDescriptionText(
          learningLemma!['description'] as String?,
        )!;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 42.0, vertical: 24.0),
          child: Center(
            child: MatchScriptAwareText(
              lemma: learningLemma,
              text: description,
              sessionLearningLanguageCode: widget.learningLanguage,
              sessionNativeLanguageCode: widget.nativeLanguage,
            ),
          ),
        );
      case MatchPromptKind.image:
        return MatchPromptImage(
          imageUrl: resolveAssetUrl(exerciseConcept['image_url'] as String?)!,
        );
      case MatchPromptKind.descriptionAudio:
        return MatchDescriptionAudioPrompt(
          learningLemma: learningLemma!,
          conceptId: conceptId,
          autoPlay: shouldAutoPlay,
          sessionLearningLanguageCode: widget.learningLanguage,
          sessionNativeLanguageCode: widget.nativeLanguage,
          onLemmaAudioBackfilled: widget.onLemmaAudioBackfilled,
        );
    }
  }

  Widget _buildOptions() {
    switch (_spec.options) {
      case MatchOptionsKind.imageGrid:
        return MatchImageOptionGrid(
          concepts: _allConcepts,
          selectedIndex: _selectedIndex,
          hasAnswered: _hasAnswered,
          isCorrect: _isCorrect,
          exerciseConceptId: _exerciseConceptId,
          onTap: _handleOptionTap,
        );
      case MatchOptionsKind.audioGrid:
        return MatchAudioOptionGrid(
          concepts: _allConcepts,
          selectedIndex: _selectedIndex,
          hasAnswered: _hasAnswered,
          isCorrect: _isCorrect,
          exerciseConceptId: _exerciseConceptId,
          onTap: _handleOptionTap,
        );
      case MatchOptionsKind.descriptionCards:
      case MatchOptionsKind.phraseCards:
      case MatchOptionsKind.fullCards:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            children: [
              for (var index = 0; index < _allConcepts.length; index++)
                _cardOption(index),
            ],
          ),
        );
    }
  }

  Widget _cardOption(int index) {
    final concept = _allConcepts[index];
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) {
      return const SizedBox.shrink();
    }
    final conceptId = concept.conceptId;
    final isSelected = _selectedIndex == index;
    final isCorrectAnswer = exerciseIdsEqual(conceptId, _exerciseConceptId);
    final listenForAudio = _spec.complete == MatchCompleteMode.waitForAudio &&
        isSelected &&
        isCorrectAnswer &&
        _isCorrect &&
        _waitingForAudio;

    return SelectableConceptCardWidget(
      learningLemma: learningLemma,
      nativeLemma: concept['native_lemma'] as Map<String, dynamic>?,
      conceptId: conceptId,
      isSelected: isSelected,
      isCorrectAnswer: isCorrectAnswer,
      hasAnswered: _hasAnswered,
      isCorrect: _isCorrect,
      onTap: () => _handleOptionTap(index),
      displayMode: _spec.options == MatchOptionsKind.descriptionCards
          ? CardDisplayMode.description
          : CardDisplayMode.phrase,
      autoPlay: _spec.options != MatchOptionsKind.descriptionCards,
      sessionLearningLanguageCode: widget.learningLanguage,
      onLemmaAudioBackfilled: widget.onLemmaAudioBackfilled,
      onPlaybackComplete:
          listenForAudio ? _handleCorrectAnswerAudioComplete : null,
    );
  }

  Widget _selectedAudioDescription() {
    if (_selectedIndex == null || _selectedIndex! >= _allConcepts.length) {
      return const SizedBox.shrink();
    }
    final learningLemma = _allConcepts[_selectedIndex!]['learning_lemma']
        as Map<String, dynamic>?;
    final description = learningLemma?['description'] as String?;
    if (description == null || description.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56.0, vertical: 26.0),
      child: MatchScriptAwareText(
        lemma: learningLemma!,
        text: description,
        sessionLearningLanguageCode: widget.learningLanguage,
        sessionNativeLanguageCode: widget.nativeLanguage,
        style: Theme.of(context).textTheme.bodyLarge ?? const TextStyle(),
      ),
    );
  }
}

class MatchPhraseDescriptionExerciseWidget extends MatchExerciseWidget {
  const MatchPhraseDescriptionExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
  }) : super(layout: MatchExerciseLayout.phraseDescription);
}

class MatchDescriptionPhraseExerciseWidget extends MatchExerciseWidget {
  const MatchDescriptionPhraseExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
  }) : super(layout: MatchExerciseLayout.descriptionPhrase);
}

class MatchInfoImageExerciseWidget extends MatchExerciseWidget {
  const MatchInfoImageExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
  }) : super(layout: MatchExerciseLayout.infoImage);
}

class MatchImageInfoExerciseWidget extends MatchExerciseWidget {
  const MatchImageInfoExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
  }) : super(layout: MatchExerciseLayout.imageInfo);
}

class MatchAudioImageExerciseWidget extends MatchExerciseWidget {
  const MatchAudioImageExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
  }) : super(layout: MatchExerciseLayout.audioImage);
}

class MatchImageAudioExerciseWidget extends MatchExerciseWidget {
  const MatchImageAudioExerciseWidget({
    super.key,
    required super.exercise,
    super.nativeLanguage,
    super.learningLanguage,
    super.autoPlay = false,
    required super.onComplete,
    super.onExerciseStart,
    super.onExerciseComplete,
    super.onLemmaAudioBackfilled,
    super.onCanSubmitChanged,
  }) : super(layout: MatchExerciseLayout.imageAudio);
}

typedef MatchImageAudioExerciseWidgetKey = GlobalKey<MatchExerciseWidgetState>;
