import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';

/// Where a finished review goes: [LessonService.record] (outbox first, offline-safe).
typedef CourseReviewSender = Future<void> Function(PendingLesson lesson);

enum CourseReviewStage {
  /// Waiting for the due cards.
  loading,

  /// Nothing is due: a quiet note.
  empty,

  /// The due cards did not load.
  failed,

  /// A card's question is on screen ([CourseReviewController.card]).
  card,

  /// Every card is done.
  done,
}

/// A review of the due theory cards (`POST /course/review {due_only, max_n: 10}`), card by card,
/// each asked by its question. The answers go out as ONE lesson of kind `learned` when the review
/// is finished or left ([finish]), with what was answered by then.
///
/// The answers are kept in memory until then, not as an outbox draft: the outbox has one draft
/// slot, which a word lesson left open on the Learn tab holds. If the app is killed mid-review
/// the answers are lost, and the cards simply stay due.
class CourseReviewController extends ChangeNotifier {
  CourseReviewController({
    required this.userId,
    required this.nativeLanguage,
    required this.learningLanguage,
    CourseService service = const CourseService(),
    CourseReviewSender? sender,
    DateTime Function() clock = DateTime.now,
  })  : _service = service,
        _sender = sender ?? _record,
        _clock = clock {
    card = CourseCardController(
      recorder: (answer, kind) async => _answers.add(answer),
      service: service,
      clock: clock,
      canRecord: userId != null,
    );
  }

  static const maxCards = 10;

  final int? userId;
  final String nativeLanguage;
  final String learningLanguage;
  final CourseService _service;
  final CourseReviewSender _sender;
  final DateTime Function() _clock;

  /// The card on screen.
  late final CourseCardController card;

  final List<TheoryAnswer> _answers = [];
  List<TheoryCard> _cards = const [];
  int _index = 0;
  CourseReviewStage _stage = CourseReviewStage.loading;
  Future<bool>? _finished;
  bool _disposed = false;

  CourseReviewStage get stage => _stage;

  /// The position of the card on screen, from 0.
  int get index => _index;

  /// How many cards this review asks.
  int get total => _cards.length;

  /// The answers given so far, oldest first.
  List<TheoryAnswer> get answers => List.unmodifiable(_answers);

  /// Completes once the lesson went to the outbox (and, when online, to the API).
  Future<bool> get finished => _finished ?? Future.value(false);

  static Future<void> _record(PendingLesson lesson) async {
    await LessonService.record(lesson);
  }

  /// Loads the due cards and shows the first one. Cards whose question this app cannot play are
  /// left out: there is nothing to answer on them.
  Future<void> start() async {
    _stage = CourseReviewStage.loading;
    _notify();
    try {
      final due = await _service.review(
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        dueOnly: true,
        maxN: maxCards,
      );
      if (_disposed) return;
      _cards = [
        for (final item in due)
          if (item.question != null) item.questionFirst(),
      ];
      _index = 0;
      if (_cards.isEmpty) {
        _stage = CourseReviewStage.empty;
      } else {
        _stage = CourseReviewStage.card;
        card.show(_cards.first);
      }
    } catch (_) {
      if (_disposed) return;
      _stage = CourseReviewStage.failed;
    }
    _notify();
  }

  /// On to the next card, or done after the last one (which sends the lesson).
  void next() {
    if (_stage != CourseReviewStage.card) return;
    if (_index + 1 < _cards.length) {
      _index++;
      card.show(_cards[_index]);
    } else {
      _stage = CourseReviewStage.done;
      unawaited(finish());
    }
    _notify();
  }

  /// Sends what was answered as one `learned` lesson, once. True when a lesson was sent (the
  /// board should refresh); nothing is sent without answers or without a signed-in user.
  Future<bool> finish() => _finished ??= _send();

  Future<bool> _send() async {
    final user = userId;
    if (user == null || _answers.isEmpty) return false;
    try {
      await _sender(PendingLesson(
        id: LessonService.newLessonId(),
        userId: user,
        kind: CourseCardController.kindLearned,
        exercises: const [],
        theoryExercises: [for (final answer in _answers) answer.toJson()],
        nativeLanguage: nativeLanguage,
        savedAt: _clock(),
      ));
    } catch (_) {
      // LessonService keeps what it could; the review must not break on storage trouble.
    }
    return true;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    card.dispose();
    super.dispose();
  }
}
