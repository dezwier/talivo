/// How a single physical card face presents its lemma and related chrome.
enum DictionaryFacePresentationMode {
  /// Full lemma row: description, IPA, example, audio, etc. (any physical face when used as mode).
  immersion,

  /// Native + learning rows and embedded grammar breakdown (hub “back”).
  explanation,

  /// Same shell as immersion but only the phrase row: no IPA, description, or example.
  reproduction,
}

/// Presentation mode for each face of a two-sided flashcard.
///
/// [languagesToShow] order maps to faces as elsewhere: first code → back, second → front.
/// For [testing], pass `[learning, native]` so front is native and back is learning.
class DictionaryFlashcardFacePair {
  final DictionaryFacePresentationMode frontMode;
  final DictionaryFacePresentationMode backMode;

  const DictionaryFlashcardFacePair({
    required this.frontMode,
    required this.backMode,
  });

  /// Learning language immersion on front; native + grammar breakdown (explanation) on back.
  static const DictionaryFlashcardFacePair learning =
      DictionaryFlashcardFacePair(
    frontMode: DictionaryFacePresentationMode.immersion,
    backMode: DictionaryFacePresentationMode.explanation,
  );

  /// Native reproduction on front; learning immersion on back (same rich face as learning-mode front).
  static const DictionaryFlashcardFacePair testing =
      DictionaryFlashcardFacePair(
    frontMode: DictionaryFacePresentationMode.reproduction,
    backMode: DictionaryFacePresentationMode.immersion,
  );

  /// Learning immersion on front; native reproduction on back (exercise input cards).
  static const DictionaryFlashcardFacePair input =
      DictionaryFlashcardFacePair(
    frontMode: DictionaryFacePresentationMode.immersion,
    backMode: DictionaryFacePresentationMode.reproduction,
  );

  bool get useExplanationBackLayout =>
      backMode == DictionaryFacePresentationMode.explanation;

  /// Reproduction on front, immersion on back (Cards testing stack).
  bool get isTestingStack =>
      frontMode == DictionaryFacePresentationMode.reproduction &&
      backMode == DictionaryFacePresentationMode.immersion;
}
