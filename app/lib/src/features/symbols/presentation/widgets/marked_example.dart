import 'package:flutter/painting.dart';

/// Letters of the Arabic script that do not join to the letter after them.
const _noForward = 'اأإآدذرزوؤةىژڈڑےډړږۀںۍء';
const _joiner = '\u200D';

/// A vowel mark of Arabic or Hebrew: it sits on the letter before it.
bool _isMark(int unit) =>
    (unit >= 0x064B && unit <= 0x065F) || unit == 0x0670 || (unit >= 0x06D6 && unit <= 0x06ED) || (unit >= 0x0591 && unit <= 0x05C7);

bool _isArabicLetter(String char) {
  final unit = char.codeUnitAt(0);
  return unit >= 0x0620 && unit <= 0x06FF && !_isMark(unit);
}

/// [text] with [symbol] at [mark] (one character where the word has another there, and the
/// vowel marks on it) in [marked], the rest as it is; all of [text] plain when [mark] is null or
/// outside it.
///
/// Arabic letters change shape by their neighbours, and a change of style between two letters
/// can cut that: where the marked letter joins a neighbour, a zero-width joiner on each side of
/// the cut keeps both in their joined shapes.
InlineSpan markedExample(String text, int? mark, {String symbol = '', required TextStyle marked}) {
  if (mark == null || mark < 0 || mark >= text.length) return TextSpan(text: text);
  final shape = symbol.replaceAll('ـ', '');
  var end = mark + (shape.isNotEmpty && text.startsWith(shape, mark) ? shape.length : 1);
  while (end < text.length && _isMark(text.codeUnitAt(end))) {
    end++;
  }
  var previous = mark - 1;
  while (previous >= 0 && _isMark(text.codeUnitAt(previous))) {
    previous--;
  }
  final letter = text[mark];
  final arabic = _isArabicLetter(letter);
  final joinsBefore =
      arabic && previous >= 0 && _isArabicLetter(text[previous]) && !_noForward.contains(text[previous]) && letter != 'ء';
  final joinsAfter =
      arabic && end < text.length && _isArabicLetter(text[end]) && !_noForward.contains(letter) && text[end] != 'ء';
  return TextSpan(children: [
    if (mark > 0) TextSpan(text: text.substring(0, mark) + (joinsBefore ? _joiner : '')),
    TextSpan(
      text: (joinsBefore ? _joiner : '') + text.substring(mark, end) + (joinsAfter ? _joiner : ''),
      style: marked,
    ),
    if (end < text.length) TextSpan(text: (joinsAfter ? _joiner : '') + text.substring(end)),
  ]);
}
