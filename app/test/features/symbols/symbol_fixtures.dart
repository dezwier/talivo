import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/ink.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

SymbolCard kana(
  String key,
  String symbol,
  String sound, {
  String deck = 'hiragana',
  String group = 'vowels',
  bool inDeck = false,
  int bin = 0,
  bool due = false,
  bool graduated = false,
  List<String> accept = const [],
}) =>
    SymbolCard(
      key: '$deck.$key',
      symbol: symbol,
      romanization: sound,
      deckKey: deck,
      groupKey: group,
      kind: 'basic',
      accept: accept,
      inDeck: inDeck,
      leitnerBin: bin,
      due: due,
      graduated: graduated,
    );

/// Five vowels and the k row of hiragana, and three katakana.
SymbolBoard board({Set<String> learned = const {}, Set<String> due = const {}, int bin = 1}) {
  SymbolCard c(String key, String symbol, String sound, String deck, String group) => kana(
        key,
        symbol,
        sound,
        deck: deck,
        group: group,
        inDeck: learned.contains('$deck.$key'),
        bin: learned.contains('$deck.$key') ? bin : 0,
        due: due.contains('$deck.$key'),
      );
  return SymbolBoard(learningLanguage: 'jp', decks: [
    SymbolDeck(key: 'hiragana', name: 'Hiragana', groups: [
      SymbolGroup(key: 'vowels', kind: 'basic', symbols: [
        c('a', 'あ', 'a', 'hiragana', 'vowels'),
        c('i', 'い', 'i', 'hiragana', 'vowels'),
        c('u', 'う', 'u', 'hiragana', 'vowels'),
        c('e', 'え', 'e', 'hiragana', 'vowels'),
        c('o', 'お', 'o', 'hiragana', 'vowels'),
      ]),
      SymbolGroup(key: 'k', kind: 'basic', symbols: [
        c('ka', 'か', 'ka', 'hiragana', 'k'),
        c('ki', 'き', 'ki', 'hiragana', 'k'),
      ]),
    ]),
    SymbolDeck(key: 'katakana', name: 'Katakana', groups: [
      SymbolGroup(key: 'vowels', kind: 'basic', symbols: [
        c('a', 'ア', 'a', 'katakana', 'vowels'),
        c('i', 'イ', 'i', 'katakana', 'vowels'),
        c('u', 'ウ', 'u', 'katakana', 'vowels'),
      ]),
    ]),
  ]);
}

/// Has every sound, without a player or a connection; [ahead] says what it was asked to fetch ahead.
class FakeSymbolAudio implements SymbolAudioService {
  final ahead = <({List<String> keys, String language, bool Function()? wanted})>[];

  @override
  Future<void> play(SymbolCard card, {required String learningLanguage}) async {}

  @override
  Future<void> keepAhead(
    SymbolLessonCounts counts, {
    required String learningLanguage,
    bool Function()? wanted,
  }) async =>
      ahead.add((
        keys: [for (final card in symbolsToHearNext(counts)) card.key],
        language: learningLanguage,
        wanted: wanted,
      ));
}

/// A reader that reads every drawing as [reads] (null: it cannot read).
class FakeReader implements HandwritingReader {
  FakeReader(this.reads);

  List<String>? reads;
  int asked = 0;

  /// The languages it was asked to get ready for.
  final prepared = <String>[];

  @override
  Future<bool> prepare(String language) async {
    prepared.add(language);
    return reads != null;
  }

  @override
  Future<List<String>?> read(String language, List<InkStroke> strokes, {required double padSize}) async {
    asked++;
    return reads;
  }
}
