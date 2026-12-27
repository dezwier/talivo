import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// The symbols board of the signed-in learner and their language pair, as the Course tab's
/// controller keeps its board.
///
/// [setPair] follows the signed-in user and their languages: another user or pair drops the old
/// board at once and loads its own, and a load that finishes after a newer one started is dropped.
/// [refresh] reloads the same pair after a lesson, keeping the board on screen meanwhile.
/// [forgetUnless] drops the board of a user who signed out, also while the tab is not shown.
class SymbolsController extends ChangeNotifier {
  SymbolsController({SymbolsService service = const SymbolsService()}) : _service = service;

  final SymbolsService _service;

  int? _userId;
  String? _native;
  String? _learning;
  SymbolBoard? _board;
  Set<String>? _deckKeys;
  bool _loading = false;
  bool _failed = false;
  int _ticket = 0;
  bool _disposed = false;

  SymbolBoard? get board => _board;
  String? get nativeLanguage => _native;
  String? get learningLanguage => _learning;

  /// True while a pair's first board loads (not during a [refresh]).
  bool get loading => _loading;

  /// The last load failed and there is no board to show.
  bool get failed => _failed;

  /// The board came back without a symbol.
  bool get isEmpty => _board != null && _board!.symbols.isEmpty;

  /// The decks the filter picks (every deck until it says otherwise).
  Set<String> get deckKeys {
    final all = {for (final deck in _board?.decks ?? const <SymbolDeck>[]) deck.key};
    final picked = _deckKeys?.intersection(all) ?? const <String>{};
    return picked.isEmpty ? all : picked;
  }

  /// The filter leaves a deck out: the filter button shows its dot.
  bool get isFiltered => deckKeys.length < (_board?.decks.length ?? 0);

  /// The board of the picked decks: what the lessons and the bins are about.
  SymbolBoard? get picked => _board?.only(_deckKeys);

  /// The deck New learns from: the first picked one with a symbol left to learn.
  SymbolDeck? get deck {
    final board = picked;
    return board == null ? null : symbolDeckToLearn(board);
  }

  /// What the start card offers.
  SymbolLessonCounts get counts {
    final board = picked;
    return board == null ? SymbolLessonCounts.empty : SymbolLessonCounts.of(board);
  }

  /// The filter's decks; none picked is every deck.
  void selectDecks(Set<String> keys) {
    final next = keys.isEmpty ? null : Set<String>.of(keys);
    if (setEquals(next, _deckKeys)) return;
    _deckKeys = next;
    _notify();
  }

  static String? _code(String? language) {
    final code = language?.trim().toLowerCase();
    return code == null || code.isEmpty ? null : code;
  }

  /// Back on the tab: the same user and pair reload the board shown (a lesson may have moved the
  /// bins meanwhile); a user or pair changed elsewhere loads its own board.
  Future<void> resume({int? userId, required String? nativeLanguage, required String? learningLanguage}) {
    if (_same(userId, nativeLanguage, learningLanguage)) {
      return _board == null && !_failed ? Future<void>.value() : refresh();
    }
    return setPair(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  /// Shows [userId]'s symbols of [nativeLanguage]-[learningLanguage]; the same again does nothing.
  Future<void> setPair({int? userId, required String? nativeLanguage, required String? learningLanguage}) async {
    if (_same(userId, nativeLanguage, learningLanguage)) return;
    _reset(userId, _code(nativeLanguage), _code(learningLanguage));
    if (_loading) await _load();
  }

  void forgetUnless(int? userId) {
    if (userId == _userId) return;
    _reset(userId, null, null);
  }

  bool _same(int? userId, String? nativeLanguage, String? learningLanguage) =>
      userId == _userId && _code(nativeLanguage) == _native && _code(learningLanguage) == _learning;

  void _reset(int? userId, String? native, String? learning) {
    _userId = userId;
    _native = native;
    _learning = learning;
    _ticket++;
    _board = null;
    _deckKeys = null;
    _failed = false;
    _loading = native != null && learning != null;
    _notify();
  }

  /// Loads the current pair's board again.
  Future<void> refresh() async {
    if (_native == null || _learning == null) return;
    if (_board == null) {
      _loading = true;
      _failed = false;
      _notify();
    }
    await _load();
  }

  Future<void> _load() async {
    final ticket = ++_ticket;
    try {
      final board = await _service.board(nativeLanguage: _native!, learningLanguage: _learning!);
      if (ticket != _ticket || _disposed) return;
      _board = board;
      _failed = false;
    } catch (_) {
      if (ticket != _ticket || _disposed) return;
      _failed = _board == null; // a failed refresh keeps the board it has
    }
    _loading = false;
    _notify();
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
