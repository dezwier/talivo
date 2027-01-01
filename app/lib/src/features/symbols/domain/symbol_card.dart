import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/held_back.dart';

List<Map<String, dynamic>> _maps(Object? value) => [
      if (value is List)
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

String _str(Object? value) => value is String ? value : '';

/// A word that shows a symbol in use.
class SymbolExample {
  const SymbolExample({required this.text, this.romanization = '', this.meaning, this.mark});

  final String text;
  final String romanization;

  /// The word in the learner's own language; null when the server found none.
  final String? meaning;

  /// Where the symbol is in [text] (the index of its character), for a symbol that looks
  /// different inside a word (an Arabic letter's joined shape): the card colours it.
  final int? mark;

  static SymbolExample? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = _str(json['text']);
    if (text.isEmpty) return null;
    final meaning = _str(json['meaning']);
    return SymbolExample(
      text: text,
      romanization: _str(json['romanization']),
      meaning: meaning.isEmpty ? null : meaning,
      mark: switch (json['mark']) { final int mark when mark >= 0 && mark < text.length => mark, _ => null },
    );
  }
}

/// One symbol of a script as a card: what it looks like, how it sounds, and the learner's
/// Leitner state for it.
class SymbolCard {
  const SymbolCard({
    required this.key,
    required this.symbol,
    required this.romanization,
    this.deckKey = '',
    this.groupKey = '',
    this.kind = '',
    this.label,
    this.traceOnly = false,
    this.accept = const [],
    this.silent = false,
    this.example,
    this.inDeck = false,
    this.leitnerBin = 0,
    this.graduated = false,
    this.due = false,
  });

  /// The symbol's lasting id within its language, e.g. `hiragana.ka`.
  final String key;
  final String symbol;
  final String romanization;
  final String deckKey;
  final String groupKey;

  /// `basic`, `voiced`, `combination`, `special` or `foreign`.
  final String kind;

  /// What to show for the sound when [romanization] alone is not enough (two symbols share it).
  final String? label;

  /// A piece of joined writing (an Arabic letter's shape inside a word) that no handwriting
  /// reader knows: a lesson has it traced where it would have it drawn from memory.
  final bool traceOnly;

  /// Other characters a handwriting reader may give for this symbol (a look-alike of another
  /// script, its full-size form): read as the symbol itself.
  final List<String> accept;

  /// A symbol without a sound of its own: it has no audio.
  final bool silent;
  final SymbolExample? example;
  final bool inDeck;
  final int leitnerBin;
  final bool graduated;
  final bool due;

  /// The sound as the learner reads it.
  String get sound => label ?? romanization;

  /// The sound where there is little room (a tile): the bare sound when the label is long.
  String get shortSound => sound.length > 6 && romanization.length <= 6 ? romanization : sound;

  factory SymbolCard.fromJson(Map<String, dynamic> json, {String deckKey = '', String groupKey = '', String kind = ''}) =>
      SymbolCard(
        key: _str(json['key']),
        symbol: _str(json['symbol']),
        romanization: _str(json['romanization']),
        deckKey: deckKey,
        groupKey: groupKey,
        kind: kind,
        label: _str(json['label']).isEmpty ? null : _str(json['label']),
        traceOnly: json['trace_only'] == true,
        accept: [
          if (json['accept'] case final List<dynamic> accept)
            for (final item in accept)
              if (item is String && item.isNotEmpty) item,
        ],
        silent: json['silent'] == true,
        example: SymbolExample.fromJson(json['example']),
        inDeck: json['in_deck'] == true,
        leitnerBin: (json['leitner_bin'] as num?)?.toInt() ?? 0,
        graduated: json['graduated'] == true,
        due: json['due'] == true,
      );
}

/// A row of a deck: symbols taught together (the ka-row, the voiced ones).
class SymbolGroup {
  const SymbolGroup({required this.key, required this.kind, this.symbols = const []});

  final String key;
  final String kind;
  final List<SymbolCard> symbols;
}

/// One set of symbols of a language: Hiragana, Katakana, the Thai consonants.
class SymbolDeck {
  const SymbolDeck({required this.key, required this.name, this.scriptCode = '', this.groups = const []});

  final String key;
  final String name;
  final String scriptCode;
  final List<SymbolGroup> groups;

  /// Its symbols in teaching order.
  Iterable<SymbolCard> get symbols => groups.expand((group) => group.symbols);

  factory SymbolDeck.fromJson(Map<String, dynamic> json) {
    final key = _str(json['key']);
    return SymbolDeck(
      key: key,
      name: _str(json['name']),
      scriptCode: _str(json['script_code']),
      groups: [
        for (final group in _maps(json['groups']))
          SymbolGroup(
            key: _str(group['key']),
            kind: _str(group['kind']),
            symbols: [
              for (final symbol in _maps(group['symbols']))
                if (_str(symbol['key']).isNotEmpty && _str(symbol['symbol']).isNotEmpty)
                  SymbolCard.fromJson(symbol, deckKey: key, groupKey: _str(group['key']), kind: _str(group['kind'])),
            ],
          ),
      ],
    );
  }
}

/// `GET /symbols`: a language's symbol decks with the learner's state.
class SymbolBoard {
  const SymbolBoard({
    required this.learningLanguage,
    this.decks = const [],
    this.leitner = const LeitnerSettings(),
    this.handwritingModel,
    this.heldBack = false,
  });

  /// Kept with [heldBackKey]: New and Review do not start from it.
  final bool heldBack;

  final String learningLanguage;
  final List<SymbolDeck> decks;

  /// How the cards move through the Leitner bins (the defaults from an API that does not say).
  final LeitnerSettings leitner;

  /// The handwriting model that reads a drawing in this language (an ML Kit tag), as the API's
  /// script_config says; null: the app's own table decides.
  final String? handwritingModel;

  /// Every symbol, deck after deck, in teaching order.
  Iterable<SymbolCard> get symbols => decks.expand((deck) => deck.symbols);

  /// This board with the decks of [keys] alone; the whole board when [keys] names none of them.
  SymbolBoard only(Set<String>? keys) {
    if (keys == null || keys.isEmpty) return this;
    final kept = [for (final deck in decks) if (keys.contains(deck.key)) deck];
    if (kept.isEmpty || kept.length == decks.length) return this;
    return SymbolBoard(
      learningLanguage: learningLanguage,
      decks: kept,
      leitner: leitner,
      handwritingModel: handwritingModel,
      heldBack: heldBack,
    );
  }

  SymbolDeck? deck(String? key) {
    for (final deck in decks) {
      if (deck.key == key) return deck;
    }
    return null;
  }

  factory SymbolBoard.fromJson(Map<String, dynamic> json) => SymbolBoard(
        learningLanguage: _str(json['learning_language']),
        decks: [for (final deck in _maps(json['decks'])) SymbolDeck.fromJson(deck)],
        leitner: LeitnerSettings.fromJson(json),
        handwritingModel: _str(json['handwriting_model']).isEmpty ? null : _str(json['handwriting_model']),
        heldBack: json[heldBackKey] == true,
      );
}

/// How a symbol's card is dressed: its deck's name, and where its deck and its row stand (the
/// card's art takes its colours from the first and its motif from the second).
class SymbolCardLook {
  const SymbolCardLook({this.deckName = '', this.deckIndex = 0, this.groupIndex = 0});

  final String deckName;
  final int deckIndex;
  final int groupIndex;

  /// [card]'s look on [board]; null for a symbol the board does not have.
  static SymbolCardLook? of(SymbolBoard board, SymbolCard card) {
    final deckIndex = board.decks.indexWhere((deck) => deck.key == card.deckKey);
    if (deckIndex < 0) return null;
    final deck = board.decks[deckIndex];
    final groupIndex = deck.groups.indexWhere((group) => group.key == card.groupKey);
    return SymbolCardLook(deckName: deck.name, deckIndex: deckIndex, groupIndex: groupIndex < 0 ? 0 : groupIndex);
  }
}
