import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/presentation/controllers/kept_board_controller.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// The symbols board ([KeptBoardController]) and the decks the filter picks from it.
class SymbolsController extends KeptBoardController<SymbolBoard> {
  SymbolsController({SymbolsService service = const SymbolsService(), super.mayFetch}) : _service = service;

  final SymbolsService _service;

  Set<String>? _deckKeys;

  /// The board came back without a symbol.
  bool get isEmpty => board?.symbols.isEmpty ?? false;

  /// The decks the filter picks (every deck until it says otherwise).
  Set<String> get deckKeys {
    final all = {for (final deck in board?.decks ?? const <SymbolDeck>[]) deck.key};
    final picked = _deckKeys?.intersection(all) ?? const <String>{};
    return picked.isEmpty ? all : picked;
  }

  /// The filter leaves a deck out: the filter button shows its dot.
  bool get isFiltered => deckKeys.length < (board?.decks.length ?? 0);

  /// The board of the picked decks: what the lessons and the bins are about.
  SymbolBoard? get picked => board?.only(_deckKeys);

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
    notifyListeners();
  }

  /// The board, and its picked decks, whose lessons were last fetched for.
  SymbolBoard? _keptAheadOf;
  Set<String> _keptAheadDecks = const {};

  /// Fetches ahead what the next lessons of the picked decks need from the network, once for each
  /// board that came from the API: the sounds (again for another pick), and the handwriting model
  /// where symbols are drawn.
  void keepLessonsAhead() {
    final (board, user, native, learning) = (this.board, userId, nativeLanguage, learningLanguage);
    if (board == null || user == null || !boardIsFresh) return;
    final decks = deckKeys;
    final sameBoard = identical(board, _keptAheadOf);
    if (sameBoard && setEquals(decks, _keptAheadDecks)) return;
    _keptAheadOf = board;
    _keptAheadDecks = decks;
    unawaited(SymbolAudioService.instance.keepAhead(
      counts,
      learningLanguage: board.learningLanguage,
      wanted: () => isCurrent(user, native, learning),
    ));
    if (!sameBoard && board.symbols.any((card) => !card.traceOnly)) {
      MlKitHandwritingReader.instance.prepare(board.learningLanguage).ignore();
    }
  }

  @override
  bool isHeldBack(SymbolBoard board) => board.heldBack;

  @override
  Future<SymbolBoard?> readKept(int userId, String native, String learning) =>
      _service.keptBoard(userId: userId, nativeLanguage: native, learningLanguage: learning);

  @override
  Future<ApiAnswer<SymbolBoard>> fetch(String native, String learning) =>
      _service.board(nativeLanguage: native, learningLanguage: learning);

  @override
  void boardDropped() => _deckKeys = null;
}
