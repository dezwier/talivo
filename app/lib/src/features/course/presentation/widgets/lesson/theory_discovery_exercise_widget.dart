import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';

/// A new theory card in a lesson, as a word's discovery: the card to turn and read, and the
/// lesson's shared Next button below it (the carousel records the discovery when it is tapped).
class TheoryDiscoveryExerciseWidget extends StatefulWidget {
  const TheoryDiscoveryExerciseWidget({super.key, required this.exercise, this.onExerciseStart, this.learningLanguage});

  final Exercise exercise;

  /// The lesson's learning language (the examples' speakers, [TheoryFlipCard.learningLanguage]).
  final String? learningLanguage;

  /// Called once when the card is shown: its time on screen starts.
  final void Function(Exercise exercise)? onExerciseStart;

  @override
  State<TheoryDiscoveryExerciseWidget> createState() => _TheoryDiscoveryExerciseWidgetState();
}

class _TheoryDiscoveryExerciseWidgetState extends State<TheoryDiscoveryExerciseWidget> {
  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.exercise.theoryCard;
    if (card == null) return const SizedBox.shrink();
    return ClozeExercisePhaseLayout(
      showEvaluationOnly: false,
      cardHorizontalPadding: 0,
      card: TheoryFlipCard(
        card: card,
        outerPadding: kLessonDictionaryCardOuterPadding,
        learningLanguage: widget.learningLanguage,
      ),
      // The room of the carousel's Next button, which floats over this space.
      bottomActions: const SizedBox(height: kExerciseNextButtonHeight),
      inputBottomPadding: 16,
    );
  }
}
