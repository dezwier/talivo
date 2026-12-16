import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What a theory card is about, from its category (the first part of its name): the label on its
/// hero ("Sounds · A1") and the colour of that label and of the key, on the card's surface. An unknown category is plain [grammar].
enum TheoryCardTopic {
  morphology(Colors.indigo),
  syntax(Colors.teal),
  phonology(Colors.deepPurple),
  orthography(Colors.blue),
  lexiconSemantics(Colors.green),
  discourse(Colors.deepOrange),
  pragmatics(Colors.pink),
  // Amber's own dark shades are too light to read on white: a dark amber-brown instead.
  introduction(Colors.amber, lightInk: Color(0xFF6D4C00)),
  grammar(Colors.blueGrey);

  const TheoryCardTopic(this._swatch, {Color? lightInk}) : _lightInk = lightInk;

  final MaterialColor _swatch;
  final Color? _lightInk;

  static TheoryCardTopic of(String category) {
    final normalized = category.trim().toLowerCase().replaceAll(RegExp(r'[-_\s]+'), '_');
    return switch (normalized) {
      'morphology' => morphology,
      'syntax' => syntax,
      'phonology' => phonology,
      'orthography' => orthography,
      'lexicon_semantics' => lexiconSemantics,
      'discourse' => discourse,
      'pragmatics' => pragmatics,
      'introduction' => introduction,
      _ => grammar,
    };
  }

  static TheoryCardTopic ofCard(TheoryCard card) => of(card.category);

  String label(AppLocalizations l10n) => switch (this) {
        morphology => l10n.theoryTopicForms,
        syntax => l10n.theoryTopicSentences,
        phonology => l10n.theoryTopicSounds,
        orthography => l10n.theoryTopicSpelling,
        lexiconSemantics => l10n.theoryTopicWords,
        discourse => l10n.theoryTopicConversation,
        pragmatics => l10n.theoryTopicUsage,
        introduction => l10n.theoryTopicLanguage,
        grammar => l10n.theoryTopicGrammar,
      };

  /// The topic's colour for text on the card's surface: its dark shade in light mode, its light
  /// shade in dark mode.
  Color ink(Brightness brightness) =>
      brightness == Brightness.light ? _lightInk ?? _swatch.shade900 : _swatch.shade100;
}
