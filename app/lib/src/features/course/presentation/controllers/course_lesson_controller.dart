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

  /// How long a lesson that kept cards can fill waits for the picked cards that are not kept.
  static const _missingCardsWait = Duration(seconds: 3);

  CourseLessonKind? _starting;
  CourseLessonKind? _kind;
  int? _userId;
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

  /// Whose lesson it is (or was: the last one), and of which pair.
  int? get userId => _userId;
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

  /// Starts a [kind] lesson (which cards: [counts], from the board): with the cards kept on the
  /// device for [userId], at once when that is all of them; the others are fetched. When they do not
  /// come, other kept cards it could ask take their place ([CourseLessonCounts.candidateIds]), as
  /// far as there are. Review and Practice ask at most [courseQuestionLessonSize] cards.
  Future<CourseLessonStart> start(
    CourseLessonKind kind, {
    required int? userId,
    required String nativeLanguage,
    required String learningLanguage,
    required CourseLessonCounts counts,
  }) async {
    if (_starting != null || onScreen) return CourseLessonStart.busy;
    final ids = switch (kind) {
      CourseLessonKind.learn => counts.newCardIds,
      CourseLessonKind.review => courseReviewCardIds(counts, random: _random),
      CourseLessonKind.practice => coursePracticeCardIds(counts.practiceCardIds, random: _random),
    };
    if (ids.isEmpty) return CourseLessonStart.nothingToAsk;
    _starting = kind;
    _notify();
    try {
      final cards = await _lessonCards(kind, ids, counts.candidateIds(kind), userId, nativeLanguage, learningLanguage);
      if (_disposed) return CourseLessonStart.busy;
      final exercises = theoryLessonExercises(cards, discover: kind.discover);
      if (exercises.isEmpty) return CourseLessonStart.nothingToAsk;
      _tracking.clearPerformance();
      _recording = null;
      _kind = kind;
      _userId = userId;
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

  /// The cards [ids], in that order: the kept ones, and the others from the API. When those do not
  /// come, kept [candidates] fill their places: for New the next ones, else at random; when those can
  /// fill the lesson, it waits for the API no longer than [_missingCardsWait]. Throws when no
  /// candidate is kept either.
  Future<List<TheoryCard>> _lessonCards(CourseLessonKind kind, List<int> ids, List<int> candidates, int? userId,
      String native, String learning) async {
    final kept = userId == null
        ? const <int, TheoryCard>{}
        : await _service.keptCards(userId: userId, nativeLanguage: native, learningLanguage: learning);
    final missing = [for (final id in ids) if (!kept.containsKey(id)) id];
    final fetched = <int, TheoryCard>{};
    if (missing.isNotEmpty) {
      final others = [for (final id in candidates) if (kept.containsKey(id) && !ids.contains(id)) id];
      try {
        final request = _service.review(
          nativeLanguage: native,
          learningLanguage: learning,
          cardIds: missing,
          dueOnly: kind == CourseLessonKind.review ? true : null,
          maxN: missing.length,
        );
        final cards = await (others.length >= missing.length ? request.timeout(_missingCardsWait) : request);
        for (final card in cards) {
          // A new card in the deck already: the board was read before the lesson that added it. Not
          // asked of a kept card, whose body can be older than the board.
          if (kind != CourseLessonKind.learn || card.leitnerBin == 0) fetched[card.id] = card;
        }
      } catch (_) {
        if (kind != CourseLessonKind.learn) others.shuffle(_random ?? Random());
        final cards = [for (final id in ids.followedBy(others)) if (kept[id] case final card?) card];
        if (cards.isEmpty) rethrow;
        return cards.take(ids.length).toList();
      }
    }
    return [
      for (final id in ids)
        if (kept[id] ?? fetched[id] case final card?) card,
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
      unawaited(_keepNextQuestions(_recording!));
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
    if (recording != null) {
      unawaited(_keepNextQuestions(recording));
      _tellAnswersKept();
    }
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

  /// Once the API has the lesson ([recording]) its cards are fetched again, to keep: each gets its
  /// next question. While it waits in the outbox they cannot be: the kept cards then count as old, for
  /// the first fetch after it was taken. Before [_close], which clears the cards.
  Future<void> _keepNextQuestions(Future<bool> recording) async {
    final (user, native, learning) = (_auth.currentUser?.id, _native, _learning);
    final ids = {
      for (final exercise in _exercises)
        if (exercise.theoryCard case final card?) card.id,
    }.toList();
    if (user == null || native == null || learning == null) return;
    if (!await recording) {
      return _service.markKeptCardsOld(userId: user, nativeLanguage: native, learningLanguage: learning);
    }
    await _service.keepCards(
      userId: user,
      nativeLanguage: native,
      learningLanguage: learning,
      ids: ids,
      again: true,
      wanted: () => _auth.currentUser?.id == user,
    );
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
