import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';

/// Where an answer goes. [kind] is the lesson kind: `new` for a discovery, `learned` for a
/// question on a card in the deck.
typedef TheoryAnswerRecorder = Future<void> Function(TheoryAnswer answer, String kind);

/// What a card shows now.
enum TheoryCardStage {
  /// Waiting for `GET /course/cards/{id}`.
  loading,

  /// The card does not exist (yet): "coming soon".
  unavailable,

  /// The card could not be loaded (no connection, a server error): try again.
  failed,

  /// The front: image, title, rule, table or examples.
  front,

  /// The back: the question, not answered yet.
  question,

  /// The question is done: its explanation and the front.
  answered,
}

/// One theory card on screen: opens it, steps from side to side and records each answer.
///
/// A new card (`face_first == rule`) shows its front; [addToDeck] records a discovery and then
/// offers the question as practice, which is not recorded. A card in the deck
/// (`face_first == question`) asks its question first; [answer] records it and shows the front.
class CourseCardController extends ChangeNotifier {
  CourseCardController({
    required TheoryAnswerRecorder recorder,
    CourseService service = const CourseService(),
    DateTime Function() clock = DateTime.now,
    this.canRecord = true,
  })  : _recorder = recorder,
        _service = service,
        _clock = clock,
        _shownAt = clock();

  /// Records every answer as a lesson of its own through the lesson outbox, so it survives being
  /// offline. Without a [userId] (signed out) nothing can be recorded: a new card cannot be
  /// added ([canRecord] is false).
  factory CourseCardController.recordingLessons({
    required int? userId,
    required String? nativeLanguage,
    CourseService service = const CourseService(),
    DateTime Function() clock = DateTime.now,
  }) {
    return CourseCardController(
      recorder: userId == null
          ? (answer, kind) async {}
          : lessonRecorder(userId: userId, nativeLanguage: nativeLanguage, clock: clock),
      service: service,
      clock: clock,
      canRecord: userId != null,
    );
  }

  /// Sends one answer as a theory-only lesson ([LessonService.record]); never throws.
  static TheoryAnswerRecorder lessonRecorder({
    required int userId,
    String? nativeLanguage,
    DateTime Function() clock = DateTime.now,
  }) {
    return (answer, kind) async {
      try {
        await LessonService.record(PendingLesson(
          id: LessonService.newLessonId(),
          userId: userId,
          kind: kind,
          exercises: const [],
          theoryExercises: [answer.toJson()],
          nativeLanguage: nativeLanguage,
          savedAt: clock(),
        ));
      } catch (_) {
        // Storage trouble must never reach the card; LessonService keeps what it could.
      }
    };
  }

  static const kindNew = 'new';
  static const kindLearned = 'learned';

  /// False when answers go nowhere (signed out): no "Add to my cards".
  final bool canRecord;

  final TheoryAnswerRecorder _recorder;
  final CourseService _service;
  final DateTime Function() _clock;

  TheoryCard? _card;
  int? _cardId;
  TheoryCardStage _stage = TheoryCardStage.loading;
  bool _added = false;
  bool _practicing = false;
  TheoryResult? _lastResult;
  DateTime _shownAt;
  final List<TheoryAnswer> _answers = [];
  final List<Future<void>> _recording = [];
  int _openCount = 0;
  bool _disposed = false;

  TheoryCard? get card => _card;
  TheoryCardStage get stage => _stage;

  /// The card was added to the deck here.
  bool get added => _added;

  /// The question on screen is practice after adding: it is not recorded.
  bool get practicing => _practicing;

  /// A new card offers "Add to my cards".
  bool get canAdd => canRecord && _card != null && _card!.faceFirst == TheoryFace.rule && !_added;

  /// How the last question went; null before one is done.
  TheoryResult? get lastResult => _lastResult;

  /// The answers recorded on this controller, oldest first.
  List<TheoryAnswer> get answers => List.unmodifiable(_answers);

  /// Completes once every answer recorded so far was tried: in the API's hands, or in the
  /// outbox when offline. Never throws.
  Future<void> get recorded => Future.wait(List.of(_recording));

  /// Loads card [cardId] and shows it.
  Future<void> open(int cardId) async {
    final ticket = ++_openCount;
    _cardId = cardId;
    _card = null;
    _stage = TheoryCardStage.loading;
    _notify();
    try {
      final card = await _service.card(cardId);
      if (ticket != _openCount) return;
      if (card == null) {
        _stage = TheoryCardStage.unavailable;
        _notify();
      } else {
        show(card);
      }
    } catch (_) {
      if (ticket != _openCount) return;
      _stage = TheoryCardStage.failed;
      _notify();
    }
  }

  /// Loads the card of the last [open] again.
  Future<void> retry() async {
    final id = _cardId;
    if (id != null) await open(id);
  }

  /// Shows [card], already loaded (a review or a lesson brings its cards along).
  void show(TheoryCard card) {
    _openCount++;
    _card = card;
    _cardId = card.id;
    _added = false;
    _practicing = false;
    _lastResult = null;
    _shownAt = _clock();
    _stage = card.faceFirst == TheoryFace.question && card.question != null
        ? TheoryCardStage.question
        : TheoryCardStage.front;
    _notify();
  }

  /// "Add to my cards": records the discovery, then offers the question as practice.
  Future<void> addToDeck() async {
    final card = _card;
    if (card == null || !canAdd) return;
    final now = _clock();
    // The discovery runs from showing the front to adding it.
    final discovery = TheoryAnswer(
      cardId: card.id,
      exerciseType: TheoryExerciseType.discovery,
      result: TheoryResult.success,
      startTime: _shownAt,
      endTime: now,
    );
    _added = true;
    if (card.question != null) {
      _practicing = true;
      _stage = TheoryCardStage.question;
      _shownAt = now;
    }
    _notify();
    await _record(discovery, kindNew);
  }

  /// The question is done with [result]; recorded unless it was practice. Once per showing.
  Future<void> answer(TheoryResult result) async {
    final card = _card;
    final question = card?.question;
    if (card == null || question == null || _stage != TheoryCardStage.question) return;
    final now = _clock();
    _lastResult = result;
    _stage = TheoryCardStage.answered;
    _notify();
    if (_practicing) return;
    await _record(
      TheoryAnswer(
        cardId: card.id,
        questionId: question.id,
        exerciseType: TheoryExerciseType.question,
        result: result,
        startTime: _shownAt,
        endTime: now,
      ),
      kindLearned,
    );
  }

  /// Leaves the practice question for the front.
  void skipPractice() {
    if (!_practicing || _stage != TheoryCardStage.question) return;
    _stage = TheoryCardStage.front;
    _notify();
  }

  Future<void> _record(TheoryAnswer answer, String kind) {
    _answers.add(answer);
    final recording = () async {
      try {
        await _recorder(answer, kind);
      } catch (_) {
        // A recorder that fails must not break the card.
      }
    }();
    _recording.add(recording);
    return recording;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
