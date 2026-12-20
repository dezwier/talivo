import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/constants/script_font_scales.dart'
    show LearningFontSizingContext;
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_evaluation_bottom_actions.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/close_exercise_intents.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_evaluation_phrase.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_fallback_turnable_exercise_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helper.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_unavailable_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/lesson_card_phrase_crossfade.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/lesson_exercise_base.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';

/// Placeholder shown instead of a typed exercise without an image or phrase;
/// null when the exercise can be shown.
Widget? typedExerciseUnavailable(
  BuildContext context, {
  required String? imageUrl,
  required bool hasPhrase,
  required VoidCallback onSkip,
}) {
  if (imageUrl == null || imageUrl.isEmpty) {
    return buildExerciseUnavailablePlaceholder(
      context,
      icon: Icons.image_not_supported,
      message: 'No image available for this concept',
      onSkip: onSkip,
    );
  }
  if (!hasPhrase) {
    return buildExerciseUnavailablePlaceholder(
      context,
      icon: Icons.info_outline,
      message: 'No phrase available for this concept',
      onSkip: onSkip,
    );
  }
  return null;
}

/// What a typed exercise shows about the concept's learning lemma.
class TypedExerciseLemma {
  TypedExerciseLemma(
    BuildContext context,
    LessonExerciseWidget widget,
    this.json,
  )   : learningLanguageCode =
            (json['language_code'] as String? ?? '').toLowerCase(),
        languages =
            Provider.of<LanguagesProvider>(context, listen: false).languages,
        scriptMeta = scriptMetaFromLemmaJson(json),
        learningFontSizingContext = learningFontSizingContextFromSessionCodes(
          sessionLearningLanguageCode: widget.learningLanguage,
          sessionNativeLanguageCode: widget.nativeLanguage,
        ),
        evalItem = PairedDictionaryItem.tryFromWorkoutConcept(
            widget.exercise.concept) {
    flagLanguageCode = learningLanguageCode.isNotEmpty
        ? learningLanguageCode
        : (widget.learningLanguage ?? '').toLowerCase();
    applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(json),
    );
    phraseRichBaseStyle =
        Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
    scriptLabel = exerciseWordInputScriptLabel(
      learningLemma: json,
      languageCode: learningLanguageCode,
    );
    evalLearningCard = evalItem?.getCardByLanguage(learningLanguageCode);
    evalEntryKind = evalLearningCard?.entryKind?.trim().toLowerCase();
  }

  final Map<String, dynamic> json;
  final String learningLanguageCode;
  final List<Language> languages;
  final ({
    String? scriptName,
    String? scriptCode,
    double? learningFontSize
  }) scriptMeta;
  final LearningFontSizingContext? learningFontSizingContext;
  final PairedDictionaryItem? evalItem;
  late final String flagLanguageCode;

  late final bool applyExerciseSizing;
  late final TextStyle phraseRichBaseStyle;
  late final String? scriptLabel;
  late final DictionaryCard? evalLearningCard;
  late final String? evalEntryKind;

  int? get id => json['id'] as int?;
}

/// The card, bottom actions, keyboard shortcuts and lemma audio of a typed exercise.
class TypedExerciseContent extends StatelessWidget {
  const TypedExerciseContent({
    super.key,
    required this.host,
    required this.lemma,
    required this.imageUrl,
    required this.cardKeyPrefix,
    required this.showDescriptionOnInput,
    required this.input,
    required this.fallbackEvaluation,
    required this.evaluationInput,
    this.evaluationFullWidth = false,
    this.fallbackFaceContentPadding = const EdgeInsets.fromLTRB(16, 8, 16, 16),
    required this.canSubmit,
    required this.onSubmit,
    required this.onSkip,
    required this.onHint,
    this.escapeSkips = false,
  });

  final TypedExerciseStateMixin host;
  final TypedExerciseLemma lemma;
  final String imageUrl;
  final String cardKeyPrefix;

  /// Lesson card shows the description already while typing.
  final bool showDescriptionOnInput;
  final Widget input;

  /// Evaluated phrase on the fallback card (no dictionary lesson card).
  final Widget fallbackEvaluation;

  /// The learner's answer, compared with the phrase on the lesson card.
  final String evaluationInput;
  final bool evaluationFullWidth;
  final EdgeInsets fallbackFaceContentPadding;
  final bool canSubmit;
  final VoidCallback onSubmit;
  final VoidCallback onSkip;
  final VoidCallback onHint;

  /// Escape skips while typing.
  final bool escapeSkips;

  @override
  Widget build(BuildContext context) {
    final widget = host.widget;
    final waitingForAudio = host.waitingForAudio;
    final evalItem = lemma.evalItem;
    final originalPhrase = host.originalPhrase;
    final showEvaluationOnly = host.hasAnswered && host.isEvaluated;
    final showActionButtons =
        host.canInteract && !host.inputCardPhysicalBackFaceVisible;
    final showEnterButton = host.canInteract && canSubmit;
    final evalLanguages = evalItem == null
        ? const <String>[]
        : lessonExerciseLanguagesToShow(
            evalItem,
            nativeLanguage: widget.nativeLanguage,
            learningLanguage: widget.learningLanguage,
          );

    final Widget lessonCard;
    if (evalItem != null && evalLanguages.length >= 2) {
      lessonCard = DictionaryItemWidget(
        key: ValueKey<String>('$cardKeyPrefix${widget.exercise.id}'),
        item: evalItem,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: exerciseLanguageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showConceptInfo: false,
        showDescription: showEvaluationOnly || showDescriptionOnInput,
        showExampleSentence: showEvaluationOnly,
        showExtraInfo: showEvaluationOnly,
        showIpa: showEvaluationOnly,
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
        prelayoutHiddenSizingFaces: true,
        flashcardFacePair: showEvaluationOnly
            ? DictionaryFlashcardFacePair.learning
            : DictionaryFlashcardFacePair.input,
        freezeHubDisplayHeight: showEvaluationOnly,
        languagesWithGender: lemma.languages
            .where((lg) => lg.hasGender)
            .map((lg) => lg.code.toLowerCase())
            .toSet(),
        languagesWithMultipleArticles: lemma.languages
            .where((lg) => lg.hasMultipleArticles)
            .map((lg) => lg.code.toLowerCase())
            .toSet(),
        frontLearningTitleOverrideBuilder: (_, __, ___) =>
            LessonCardPhraseCrossfade(
          showEvaluation: showEvaluationOnly,
          inputChild: input,
          evaluationChild: ClozeEvaluationPhrase(
            learningFlagLanguageCode: lemma.flagLanguageCode,
            isWord: lemma.evalEntryKind == 'word',
            failed: host.isEffectiveFailureAttempt,
            input: evaluationInput,
            expected: originalPhrase,
            audioCard: lemma.evalLearningCard,
            fullWidth: evaluationFullWidth,
          ),
        ),
        compactInputDescriptionSpacing: !showEvaluationOnly,
        inputDescriptionTopSpacingOverride: showEvaluationOnly ? null : 6.0,
        dismissKeyboardOnInteraction: true,
        onPhysicalBackFaceVisibleChanged: showEvaluationOnly
            ? null
            : host.onExerciseCardPhysicalBackVisibility,
        cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
      );
    } else {
      lessonCard = ClozeFallbackTurnableExerciseCard(
        imageUrl: imageUrl,
        conceptId: widget.exercise.concept['concept_id'] as int?,
        faceContentPadding: fallbackFaceContentPadding,
        onPhysicalBackFaceVisibleChanged:
            host.onExerciseCardPhysicalBackVisibility,
        frontContent: LessonCardPhraseCrossfade(
          showEvaluation: showEvaluationOnly,
          inputChild: input,
          evaluationChild: fallbackEvaluation,
        ),
        backContent: Text.rich(
          TextSpan(
            children: textSpansForSingleScriptPhrase(
              originalPhrase,
              lemma.phraseRichBaseStyle,
              scriptName: lemma.scriptMeta.scriptName,
              scriptCode: lemma.scriptMeta.scriptCode,
              learningFontSizeFromApi: lemma.scriptMeta.learningFontSize,
              applyDbScriptSizing: lemma.applyExerciseSizing,
              learningFontSizingContext: lemma.learningFontSizingContext,
            ),
          ),
          textAlign: TextAlign.center,
          textHeightBehavior: kScriptAwareRichTextHeightBehavior,
        ),
      );
    }

    Widget? bottomActions;
    if (showEvaluationOnly) {
      bottomActions = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ValueListenableBuilder<bool>(
          valueListenable: waitingForAudio,
          builder: (context, waitingAudio, _) {
            return ExerciseEvaluationBottomActions(
              showMarkAsCorrect: host.hasRedLetters,
              markAsCorrectVisible: host.hasAnswered && host.hasRedLetters,
              markAsCorrectInteractive: host.hasAnswered && host.hasRedLetters,
              nextVisible: host.hasAnswered && !waitingAudio,
              nextInteractive: host.hasAnswered && !waitingAudio,
              markAsCorrectSelected: host.markAsCorrectOverride,
              onMarkAsCorrectPressed: () => host.setMarkAsCorrectOverride(
                !host.markAsCorrectOverride,
              ),
              onNextPressed: host.handleSecondNext,
            );
          },
        ),
      );
    } else if (showActionButtons) {
      bottomActions = ExerciseActionButtonsRow(
        showEnterButton: showEnterButton,
        onSkip: onSkip,
        onHint: onHint,
        onEnter: onSubmit,
      );
    }

    final showEnterShortcut =
        showEnterButton && !host.inputCardPhysicalBackFaceVisible;
    final learningLemmaId = lemma.id;

    return Shortcuts(
      shortcuts: {
        if (showEnterShortcut || (host.hasAnswered && !waitingForAudio.value))
          const SingleActivator(LogicalKeyboardKey.enter):
              const CloseExerciseNextIntent(),
        if (escapeSkips && showActionButtons)
          const SingleActivator(LogicalKeyboardKey.escape):
              const CloseExerciseSkipIntent(),
      },
      child: Actions(
        actions: {
          CloseExerciseNextIntent: CallbackAction<CloseExerciseNextIntent>(
            onInvoke: (_) {
              if (host.hasAnswered && !waitingForAudio.value) {
                host.handleSecondNext();
              } else {
                onSubmit();
              }
              return null;
            },
          ),
          CloseExerciseSkipIntent: CallbackAction<CloseExerciseSkipIntent>(
            onInvoke: (_) {
              onSkip();
              return null;
            },
          ),
          CloseExerciseHintIntent: CallbackAction<CloseExerciseHintIntent>(
            onInvoke: (_) {
              onHint();
              return null;
            },
          ),
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClozeExercisePhaseLayout(
              showEvaluationOnly: showEvaluationOnly,
              cardHorizontalPadding: 0,
              card: lessonCard,
              bottomActions: bottomActions,
            ),
            if (learningLemmaId != null &&
                host.hasAnswered &&
                waitingForAudio.value)
              Positioned(
                left: -1000,
                top: -1000,
                child: LemmaAudioPlayer(
                  lemmaId: learningLemmaId,
                  audioPath: lemma.json['audio_path'] as String?,
                  term: lemma.json['translation'] as String?,
                  languageCode: lemma.learningLanguageCode,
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
                  onPlaybackComplete: host.endAudioWait,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Skip, Hint and Enter under a typed exercise (a theory question names Skip Reveal).
class ExerciseActionButtonsRow extends StatelessWidget {
  final bool showEnterButton;
  final VoidCallback onSkip;
  final VoidCallback onHint;
  final VoidCallback onEnter;
  final String skipLabel;
  final String hintLabel;
  final String enterLabel;
  final IconData skipIcon;
  final Key? skipKey;
  final Key? hintKey;
  final Key? enterKey;

  const ExerciseActionButtonsRow({
    super.key,
    required this.showEnterButton,
    required this.onSkip,
    required this.onHint,
    required this.onEnter,
    this.skipLabel = 'Skip',
    this.hintLabel = 'Hint',
    this.enterLabel = 'Enter',
    this.skipIcon = Icons.skip_next,
    this.skipKey,
    this.hintKey,
    this.enterKey,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    ButtonStyle toneStyle(Color iconColor) => FilledButton.styleFrom(
          backgroundColor: colorScheme.surfaceContainerHigh,
          foregroundColor: colorScheme.onSurfaceVariant,
          iconColor: iconColor,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          minimumSize: const Size(0, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: kDictionaryCardHorizontalMargin,
      ),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.tonalIcon(
              key: skipKey,
              onPressed: onSkip,
              style: toneStyle(colorScheme.secondary.withValues(alpha: 0.82)),
              icon: Icon(skipIcon),
              label: Text(skipLabel),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              key: hintKey,
              onPressed: onHint,
              style: toneStyle(const Color(0xFFAE8E2D)),
              icon: const Icon(Icons.lightbulb_outline),
              label: Text(hintLabel),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              key: enterKey,
              onPressed: showEnterButton ? onEnter : null,
              style: exerciseEnterButtonStyle(context),
              icon: const Icon(Icons.keyboard_return),
              label: Text(enterLabel),
            ),
          ),
        ],
      ),
    );
  }
}
