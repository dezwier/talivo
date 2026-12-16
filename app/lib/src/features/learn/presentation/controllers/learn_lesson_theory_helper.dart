import 'dart:async';

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_results_helper.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';

/// The theory cards of the running lesson (`LearnController.theory`): asked after its word
/// exercises, their answers in the same completion.
class LessonTheoryHelper {
  LessonTheoryHelper(this._state, this._lesson, this._results);

  final LearnStateController _state;
  final LearnLessonController _lesson;
  final LessonResultsHelper _results;

  /// The lesson's theory cards, asked after its word exercises.
  List<TheoryCard> get cards => _state.theoryCards;

  /// The word exercises are done; the theory cards are on screen.
  bool get isActive => _state.isTheoryPhase;

  /// The word exercises are done: the lesson's theory cards come next. False when it has none
  /// (finish the lesson then).
  bool start() {
    if (_state.isTheoryPhase || _state.theoryCards.isEmpty) return false;
    unawaited(LemmaAudioService.stop());
    _state.setTheoryPhase(true);
    return true;
  }

  /// A theory card of the lesson was answered: it goes in this lesson's completion.
  void addAnswer(TheoryAnswer answer) {
    _lesson.addTheoryAnswer(answer);
    _results.saveDraft();
  }
}
