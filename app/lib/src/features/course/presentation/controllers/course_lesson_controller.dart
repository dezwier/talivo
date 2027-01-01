import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_results_helper.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// How [CourseLessonController.start] went.
enum CourseLessonStart {
  started,

  /// No card to ask (nothing due after all, no new card): no lesson.
  nothingToAsk,

  /// The cards did not load.
  failed,

  /// A lesson is loading or on screen already.
  busy,
}

/// A lesson of theory cards on the Course tab, run as a Learn lesson is: the same tracking
/// ([LearnLessonController]: each exercise answered once, into a [TheoryAnswer]) and the same way
/// to the API ([LessonResultsHelper]: a draft after every answer, so a lesson killed half-way still
/// counts; then the outbox, one completion per lesson under one id).
class CourseLessonController extends ChangeNotifier {
  CourseLessonController({
    required AuthProvider auth,
    CourseService service = const CourseService(),
    Random? random,
  })  : _auth = auth,
        _service = service,
        _random = random {
    _tracking.addListener(_notify);
  }

  final AuthProvider _auth;
  final CourseService _service;
  final Random? _random;
  final LearnLessonController _tracking = LearnLessonController();
  late final LessonResultsHelper _results = LessonResultsHelper(
    _auth,
    _tracking,
    () => _kind?.apiKind ?? CourseLessonKind.learn.apiKind,
    nativeLanguage: () => _native,
  );

  CourseLessonKind? _starting;
  CourseLessonKind? _kind;
  String? _native;
  String? _learning;
  List<Exercise> _exercises = const [];
  int _index = 0;
  bool _active = false;
  bool _showReport = false;
  Future<bool>? _recording;
  bool _disposed = false;

  /// The lesson whose cards are loading.
  CourseLessonKind? get starting => _starting;

  /// The lesson on screen (running or its report).
  CourseLessonKind? get kind => _kind;
  List<Exercise> get exercises => _exercises;
  int get index => _index;
  bool get isActive => _active;
  bool get showReport => _showReport;

  /// The lesson or its report covers the tab.
  bool get onScreen => _active || _showReport;
  String? get nativeLanguage => _native;
  String? get learningLanguage => _learning;
  List<TheoryAnswer> get theoryAnswers => _tracking.theoryAnswers;
  bool get hasAnswers => _tracking.hasAnswers;

  /// Told once a lesson's answers are on their way to the outbox, with the cards answered: as
  /// learned for a New lesson, as reviewed for a Review. Not for a Practice, which moves no bins.
  Future<void> Function({required Set<int> learned, required Set<int> reviewed})? onAnswersKept;

  /// Completes once the finished lesson was tried: true when the API has it (false when it waits
  /// in the outbox, or nothing was answered).
  Future<bool> get recorded => _recording ?? Future.value(false);

  /// Loads the cards of a [kind] lesson (which cards: [counts], from the board) and starts it.
  /// Practice asks at most [courseQuestionLessonSize] cards of the deck, at random.
  Future<CourseLessonStart> start(
    CourseLessonKind kind, {
    required String nativeLanguage,
    required String learningLanguage,
    required CourseLessonCounts counts,
  }) async {
    if (_starting != null || onScreen) return CourseLessonStart.busy;
    final ids = switch (kind) {
      CourseLessonKind.learn => counts.newCardIds,
      CourseLessonKind.review => counts.reviewCardIds, // null: whatever is due
      CourseLessonKind.practice => coursePracticeCardIds(counts.practiceCardIds, random: _random),
    };
    if (ids != null && ids.isEmpty) return CourseLessonStart.nothingToAsk;
    _starting = kind;
    _notify();
    try {
      final cards = await _service.review(
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        cardIds: ids,
        dueOnly: kind == CourseLessonKind.review ? true : null,
        maxN: kind == CourseLessonKind.learn ? ids!.length : courseQuestionLessonSize,
      );
      if (_disposed) return CourseLessonStart.busy;
      final exercises = theoryLessonExercises(_lessonCards(kind, cards, ids), discover: kind.discover);
      if (exercises.isEmpty) return CourseLessonStart.nothingToAsk;
      _tracking.clearPerformance();
      _recording = null;
      _kind = kind;
      _native = nativeLanguage;
      _learning = learningLanguage;
      _exercises = exercises;
      _index = 0;
      _showReport = false;
      _active = true;
      return CourseLessonStart.started;
    } catch (_) {
      return CourseLessonStart.failed;
    } finally {
      _starting = null;
      _notify();
    }
  }

  /// New cards in board order ([ids]), none already in the deck (a board read before a lesson
  /// that added it); a practice's cards in the shuffled order of [ids] (the server answers in
  /// course order); a review as the server sent it.
  static List<TheoryCard> _lessonCards(CourseLessonKind kind, List<TheoryCard> cards, List<int>? ids) {
    if (ids == null || kind == CourseLessonKind.review) return cards;
    final byId = {for (final card in cards) card.id: card};
    if (kind == CourseLessonKind.practice) {
      return [
        for (final id in ids)
          if (byId[id] case final card?) card,
      ];
    }
    return [
      for (final id in ids)
        if (byId[id] case final card? when card.leitnerBin == 0) card,
    ];
  }

  void next() {
    if (!_active || _index >= _exercises.length - 1) return;
    _index++;
    unawaited(LemmaAudioService.stop());
    _notify();
  }

  void previous() {
    if (!_active || _index == 0) return;
    _index--;
    unawaited(LemmaAudioService.stop());
    _notify();
  }

  void startExerciseTracking(Exercise exercise) => _tracking.startExerciseTracking(exercise);

  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) {
    _tracking.completeExerciseTracking(exercise, outcome, hintCount: hintCount, failureReason: failureReason);
    _results.saveDraft();
  }

  /// The last exercise is done: the report, while the lesson goes out ([recorded]).
  void finish() {
    if (!_active) return;
    _active = false;
    _showReport = true;
    unawaited(LemmaAudioService.stop());
    if (_auth.currentUser != null && _tracking.hasAnswers) {
      _recording = _results.record();
      _tellAnswersKept();
    }
    _notify();
  }

  /// Leaves the running lesson: with [save] what was answered goes out (true when the API has
  /// it), without it the lesson and its draft are dropped.
  ///
  /// The lesson closes at once; the returned future is the send. [LessonResultsHelper.record]
  /// reads the answers and queues the outbox put before [_close] queues the draft's removal.
  Future<bool> leave({required bool save}) {
    if (!_active) return Future.value(false);
    final recording = save && _auth.currentUser != null && _tracking.hasAnswers ? _results.record() : null;
    _recording = recording;
    if (recording != null) _tellAnswersKept();
    _close();
    return recording ?? Future.value(false);
  }

  /// The user or the language pair changed under a running lesson: what was answered goes to the
  /// outbox (sent now or at the next sign-in), and the lesson closes.
  void abandon() {
    if (!onScreen) return;
    if (_active) {
      _results.keepAnswers();
      _tellAnswersKept();
    }
    _close();
  }

  /// Before [_close], which clears the answers.
  void _tellAnswersKept() {
    final tell = onAnswersKept;
    final answered = {for (final answer in theoryAnswers) answer.cardId};
    if (tell == null || answered.isEmpty || _kind == CourseLessonKind.practice) return;
    final isNew = _kind == CourseLessonKind.learn;
    unawaited(tell(learned: isNew ? answered : const {}, reviewed: isNew ? const {} : answered)
        .catchError((Object _) {})); // trouble there never reaches the lesson
  }

  /// Done on the report.
  void closeReport() {
    if (!_showReport) return;
    _close();
  }

  void _close() {
    unawaited(LemmaAudioService.stop());
    _active = false;
    _showReport = false;
    _exercises = const [];
    _index = 0;
    _kind = null;
    _tracking.clearPerformance();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tracking.removeListener(_notify);
    _tracking.dispose();
    super.dispose();
  }
}
