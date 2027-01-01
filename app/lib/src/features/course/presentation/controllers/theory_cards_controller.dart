import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';

/// The Cards tab in Theory mode: the learner's learned theory cards ([theoryDeckGroups]) from the
/// Course board, and the cards themselves (their key and rule for the small cards, the whole card
/// to open), which the board does not carry: those kept on the device show with any board, the
/// others are asked by id (`POST /course/review`, at most [keysPerRequest] a request) once the API's
/// board is in. Without a connection, or while a lesson waits to be sent, nothing is asked.
///
/// The board follows the user and their pair as on the Course tab ([CourseController]: [course]
/// takes [CourseController.resume], [CourseController.setPair], [CourseController.forgetUnless]).
class TheoryCardsController extends ChangeNotifier {
  TheoryCardsController({
    CourseService service = const CourseService(),
    Future<bool> Function(int userId) mayFetch = LessonService.mayFetch,
  })  : _service = service,
        _mayFetch = mayFetch,
        course = CourseController(service: service, mayFetch: mayFetch) {
    course.addListener(_onBoard);
  }

  final CourseService _service;
  final Future<bool> Function(int userId) _mayFetch;

  /// The board of the learner's pair.
  final CourseController course;

  /// The most cards one `POST /course/review` answers.
  static const keysPerRequest = CourseService.reviewCardsPerRequest;

  List<TheoryDeckGroup> _groups = const [];
  final Map<int, TheoryCard?> _cards = {};
  final Set<int> _asking = {};
  bool _keysFailed = false;
  String? _pair;
  int _ticket = 0;
  bool _disposed = false;

  /// The learned cards in chapters (a topic at a level), in path order.
  List<TheoryDeckGroup> get groups => _groups;

  /// How many cards are learned.
  int get count => _groups.fold(0, (sum, group) => sum + group.cards.length);

  /// The card of a learned step; null while it is on its way, or when it did not load.
  TheoryCard? cardOf(int id) => _cards[id];

  /// Cards still on their way (not failed): the tile pulses where its key goes.
  bool keyPending(int id) => !_cards.containsKey(id) && !_keysFailed;

  void _onBoard() {
    final board = course.board;
    final pair = board == null ? null : '${board.nativeLanguage}-${board.learningLanguage}';
    if (pair != _pair) {
      _pair = pair;
      _ticket++;
      _cards.clear();
      _asking.clear();
    }
    _groups = board == null ? const [] : theoryDeckGroups(course.levels, course.path);
    _keysFailed = false;
    _notify();
    if (board != null) unawaited(_loadKeys(board));
  }

  Future<void> _loadKeys(CourseBoard board) async {
    final missing = [
      for (final group in _groups)
        for (final step in group.cards)
          if (!_cards.containsKey(step.id) && !_asking.contains(step.id)) step.id,
    ];
    if (missing.isEmpty) return;
    _asking.addAll(missing);
    final ticket = _ticket;
    final kept = await course.keptCards();
    if (ticket != _ticket || _disposed) return;
    missing.removeWhere((id) {
      final card = kept[id];
      if (card == null) return false;
      _cards[id] = card;
      _asking.remove(id);
      return true;
    });
    _notify();
    if (missing.isEmpty) return;
    final user = course.userId;
    final may = course.boardIsFresh && (user == null || await _mayFetch(user));
    if (ticket != _ticket || _disposed) return;
    if (!may) {
      _asking.removeAll(missing);
      // The API's board asks; when none came, the tiles show their titles alone.
      if (!course.updating) _keysFailed = true;
      _notify();
      return;
    }
    await Future.wait([
      for (var start = 0; start < missing.length; start += keysPerRequest)
        _loadChunk(board, missing.sublist(start, (start + keysPerRequest).clamp(0, missing.length)), ticket),
    ]);
  }

  Future<void> _loadChunk(CourseBoard board, List<int> ids, int ticket) async {
    try {
      final cards = await _service.review(
        nativeLanguage: board.nativeLanguage,
        learningLanguage: board.learningLanguage,
        cardIds: ids,
        maxN: ids.length,
      );
      if (ticket != _ticket || _disposed) return;
      final byId = {for (final card in cards) card.id: card};
      for (final id in ids) {
        _cards[id] = byId[id];
      }
    } catch (_) {
      if (ticket != _ticket || _disposed) return;
      _keysFailed = true; // the tiles show their titles alone; the next board load asks again
    } finally {
      if (ticket == _ticket) _asking.removeAll(ids);
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    course.removeListener(_onBoard);
    course.dispose();
    super.dispose();
  }
}
