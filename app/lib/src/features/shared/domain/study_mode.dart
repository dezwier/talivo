import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// What the app is about, app-wide, in the order the switch shows them: the symbols of the
/// language's script (Symbols), the word cards (Words: Cards and Learn as they always were), the
/// sentence cards (Phrases) or the theory cards of the Course (Rules: Cards lists the learned ones, Learn is the Course
/// path). The names are remembered on the device: never rename one.
enum StudyMode {
  symbols,
  vocabulary,
  phrases,
  theory;

  /// What the API calls the mode in rankings and trophies: "symbols", "words", "phrases" or
  /// "rules".
  String get subject => switch (this) {
        StudyMode.symbols => 'symbols',
        StudyMode.vocabulary => 'words',
        StudyMode.phrases => 'phrases',
        StudyMode.theory => 'rules',
      };

  /// The kind of the cards the mode shows; null for the modes without concept cards.
  CardKind? get cardKind => switch (this) {
        StudyMode.vocabulary => CardKind.words,
        StudyMode.phrases => CardKind.sentences,
        StudyMode.symbols || StudyMode.theory => null,
      };

  /// The mode of an API [subject]; Words for anything unknown (every older trophy is one).
  static StudyMode fromSubject(String? subject) {
    for (final mode in values) {
      if (mode.subject == subject) return mode;
    }
    return StudyMode.vocabulary;
  }

  /// Null for anything else than a [StudyMode.name].
  static StudyMode? fromName(String? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return null;
  }
}
