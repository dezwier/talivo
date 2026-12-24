import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';

/// What a handwriting reader made of a drawing of a symbol.
enum DrawingRead {
  /// It reads as the symbol.
  right,

  /// It reads as something else ([DrawingVerdict.readAs]).
  wrong,

  /// The reader gave nothing: the learner judges the drawing.
  unread,
}

class DrawingVerdict {
  const DrawingVerdict(this.read, {this.readAs});

  final DrawingRead read;

  /// What the drawing looks like most, when that is not the symbol.
  final String? readAs;
}

/// How many of the reader's best guesses may be the symbol: handwriting of one character without
/// its word is often read as a look-alike first.
const drawingTopCandidates = 3;

String _plain(String text) => text.replaceAll(RegExp(r'\s'), '');

/// Judges a drawing of [card] from the reader's [candidates], best first (null or empty: nothing
/// was read). It is right when one of the first [drawingTopCandidates] is the symbol or one of
/// its accepted look-alikes ([SymbolCard.accept]).
DrawingVerdict drawingVerdict(SymbolCard card, List<String>? candidates) {
  final read = [
    for (final candidate in candidates ?? const <String>[])
      if (_plain(candidate).isNotEmpty) _plain(candidate),
  ];
  if (read.isEmpty) return const DrawingVerdict(DrawingRead.unread);
  final wanted = {card.symbol, ...card.accept};
  for (final candidate in read.take(drawingTopCandidates)) {
    if (wanted.contains(candidate)) return const DrawingVerdict(DrawingRead.right);
  }
  return DrawingVerdict(DrawingRead.wrong, readAs: read.first);
}
