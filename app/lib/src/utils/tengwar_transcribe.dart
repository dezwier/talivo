/// Transcribe Romanized Elvish (Sindarin/Latin script) to Tengwar using Dan Smith encoding.
///
/// Output is a string of keyboard characters (1, q, a, #, `, etc.) that the Tengwar Annatar
/// font (TengwarAnnatar.ttf) renders as the Ring inscription style script.
library;

const Map<String, String> _consonant = {
  't': '1',
  'p': 'q',
  'c': 'a',
  'k': 'a',
  'q': 'z',
  'd': '2',
  'b': 'w',
  'g': 's',
  'f': 'e',
  's': '8',
  'v': 'v',
  'j': '.',
  'l': 'j',
  'r': '4',
  'h': 'h',
  'n': '5',
  'm': 't',
  'w': 'n',
  'y': 'y',
  'z': '8',
  'x': 'a8',
  'ñ': 'x',
};

const Map<String, String> _tehtaAbove = {
  'a': '#',
  'e': '\$',
  'i': '%',
  'o': '^',
  'u': '&',
  'á': '#',
  'é': '\$',
  'í': '%',
  'ó': '^',
  'ú': '&',
  'ý': 'y',
};

const String _shortCarrier = '`';

bool _isPunctuation(String char) {
  return char.length == 1 &&
      (char == '.' ||
          char == ',' ||
          char == ';' ||
          char == ':' ||
          char == '!' ||
          char == '?' ||
          char == "'" ||
          char == '"' ||
          char == '-');
}

/// Transcribes [text] in Romanized Elvish to Tengwar Annatar (Dan Smith) encoding.
///
/// Suitable for display with TengwarAnnatar font (Ring inscription style).
String transcribeToTengwar(String? text) {
  if (text == null || text.trim().isEmpty) return '';
  final buffer = StringBuffer();
  bool prevWasConsonant = false;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (char.contains(RegExp(r'\s'))) {
      buffer.write(char);
      prevWasConsonant = false;
      continue;
    }
    if (_isPunctuation(char)) {
      buffer.write(char);
      prevWasConsonant = false;
      continue;
    }
    final low = char.toLowerCase();
    if (_tehtaAbove.containsKey(low)) {
      final tehta = _tehtaAbove[low]!;
      if (tehta == 'y') {
        buffer.write(tehta);
        prevWasConsonant = true;
        continue;
      }
      if (prevWasConsonant) {
        buffer.write(tehta);
      } else {
        buffer.write(_shortCarrier);
        buffer.write(tehta);
      }
      prevWasConsonant = false;
    } else if (_consonant.containsKey(low)) {
      buffer.write(_consonant[low]);
      prevWasConsonant = true;
    } else {
      prevWasConsonant = false;
    }
  }
  return buffer.toString();
}
