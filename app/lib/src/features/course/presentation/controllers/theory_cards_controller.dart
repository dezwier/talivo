import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';

/// The Cards tab in Theory mode: the learner's learned theory cards ([theoryDeckGroups]) from the
/// Course board, and each card's key, which the board does not carry: asked by id
/// (`POST /course/review`, at most [keysPerRequest] a request) once the board is in.
///
/// The board follows the user and their pair as on the Course tab ([CourseController]: [course]
/// takes [CourseController.resume], [CourseController.setPair], [CourseController.forgetUnless]).
class TheoryCardsController extends ChangeNotifier {
  TheoryCardsController({CourseService service = const CourseService()})
      : _service = service,
        course = CourseController(service: service) {
    course.addListener(_onBoard);
  }

  final CourseService _service;

  /// The board of the learner's pair.
  final CourseController course;

  /// The most cards one `POST /course/review` answers.
  static const keysPerRequest = 30;

  List<TheoryDeckGroup> _groups = const [];
  final Map<int, String?> _keys = {};
  final Set<int> _asking = {};
  bool _keysFailed = false;
  String? _pair;
  int _ticket = 0;
  bool _disposed = false;

  /// The learned cards by stop, in path order.
  List<TheoryDeckGroup> get groups => _groups;

  /// How many cards are learned.
  int get count => _groups.fold(0, (sum, group) => sum + group.cards.length);

  /// Whether [id]'s key is known (it may be null: an old card without one).
  bool hasKey(int id) => _keys.containsKey(id);

  String? keyOf(int id) => _keys[id];

  /// Keys still on their way (not failed): the tile pulses where its key goes.
  bool keyPending(int id) => !_keys.containsKey(id) && !_keysFailed;

  void _onBoard() {
    final board = course.board;
    final pair = board == null ? null : '${board.nativeLanguage}-${board.learningLanguage}';
    if (pair != _pair) {
      _pair = pair;
      _ticket++;
      _keys.clear();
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
          if (!_keys.containsKey(step.id) && !_asking.contains(step.id)) step.id,
    ];
    if (missing.isEmpty) return;
    _asking.addAll(missing);
    final ticket = _ticket;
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
        _keys[id] = byId[id]?.content.key;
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
