import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_swipe_shell.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class SwipeExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final VoidCallback onComplete;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  })? onExerciseComplete;

  const SwipeExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
  });

  @override
  State<SwipeExerciseWidget> createState() => _SwipeExerciseWidgetState();
}

class _SwipeExerciseWidgetState extends State<SwipeExerciseWidget> {
  bool _started = false;
  final _swipeController = DictionaryCardSwipeShellController();

  @override
  void didUpdateWidget(covariant SwipeExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id) {
      _started = false;
      _markStarted();
    }
  }

  @override
  void initState() {
    super.initState();
    _markStarted();
  }

  void _markStarted() {
    if (_started) return;
    _started = true;
    widget.onExerciseStart?.call(widget.exercise);
  }

  void _onDismissed(bool swipedRight) {
    widget.onExerciseComplete?.call(
      widget.exercise,
      swipedRight ? ExerciseOutcome.succeeded : ExerciseOutcome.failed,
    );
    widget.onComplete();
  }

  static void _addLanguageCode(List<String> out, String? raw) {
    final n = raw?.trim().toLowerCase();
    if (n == null || n.isEmpty) return;
    if (!out.contains(n)) out.add(n);
  }

  List<String> _languagesToShow(PairedDictionaryItem item) {
    final out = <String>[];
    // testing mode expects [learning, native] so front=native reproduction, back=learning immersion.
    _addLanguageCode(out, widget.learningLanguage);
    _addLanguageCode(out, widget.nativeLanguage);
    for (final card in item.cards) {
      _addLanguageCode(out, card.languageCode);
    }
    return out;
  }

  Map<String, bool> _languageVisibility(List<String> codes) =>
      {for (final c in codes) c: true};

  @override
  Widget build(BuildContext context) {
    final item =
        PairedDictionaryItem.tryFromWorkoutConcept(widget.exercise.concept);
    if (item == null) {
      return const Center(child: Text('Invalid concept data'));
    }
    final languagesToShow = _languagesToShow(item);
    if (languagesToShow.length < 2) {
      return const Center(child: Text('Invalid concept data'));
    }
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((l) => l.hasGender)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((l) => l.hasMultipleArticles)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final knowButtonColor = Color.alphaBlend(
      const Color(0xFF7FAE8A).withValues(alpha: 0.42),
      colorScheme.surface,
    );
    const actionCornerRadius = 16.0;
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(actionCornerRadius),
    );
    final bottomActions = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _swipeController.swipeLeft,
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.errorContainer,
                foregroundColor: colorScheme.onErrorContainer,
                minimumSize: const Size.fromHeight(48),
                shape: actionShape,
              ),
              icon: const Icon(Icons.swipe_left_rounded),
              label: Text(l10n.learnSwipeForgot),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: _swipeController.swipeRight,
              style: FilledButton.styleFrom(
                backgroundColor: knowButtonColor,
                foregroundColor: colorScheme.onSurface,
                minimumSize: const Size.fromHeight(48),
                shape: actionShape,
              ),
              icon: const Icon(Icons.swipe_right_rounded),
              label: Text(l10n.learnSwipeKnow),
            ),
          ),
        ],
      ),
    );

    return ClozeExercisePhaseLayout(
      showEvaluationOnly: false,
      topSpacing: kLessonCardTopSpacing,
      cardHorizontalPadding: 0,
      bottomActions: bottomActions,
      card: DictionaryCardSwipeShell(
        controller: _swipeController,
        resetTrigger: widget.exercise.id,
        onDismissed: _onDismissed,
        child: DictionaryItemWidget(
          item: item,
          sourceLanguageCode: widget.nativeLanguage,
          targetLanguageCode: widget.learningLanguage,
          languagesWithGender: languagesWithGender,
          languagesWithMultipleArticles: languagesWithMultipleArticles,
          languageVisibility: _languageVisibility(languagesToShow),
          languagesToShow: languagesToShow,
          allItems: [item],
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
          useHubScrollableFaces: true,
          freezeHubDisplayHeight: true,
          flashcardFacePair: DictionaryFlashcardFacePair.testing,
          autoPlayImmersionFaceAudio: true,
          enableHorizontalFlipDrag: false,
          dismissKeyboardOnInteraction: true,
          cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
        ),
      ),
    );
  }
}
