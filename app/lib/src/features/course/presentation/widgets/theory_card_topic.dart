import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The colours of a topic on a card: [tint] fills the hero band, [ink] is the key's colour on it.
@immutable
class TheoryCardTopicColors {
  const TheoryCardTopicColors({required this.tint, required this.ink});

  final Color tint;
  final Color ink;
}

/// What a theory card is about, from its category (the first part of its name): the label on its
/// hero ("Sounds · A1") and the colour of the hero. An unknown category is plain [grammar].
enum TheoryCardTopic {
  morphology(Colors.indigo),
  syntax(Colors.teal),
  phonology(Colors.deepPurple),
  orthography(Colors.blue),
  lexiconSemantics(Colors.green),
  discourse(Colors.deepOrange),
  pragmatics(Colors.pink),
  // Amber's own dark shades are too light to read on its tint: a dark amber-brown instead.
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

  /// Light: a soft tint with the colour's dark shade. Dark: a deep tint of it on the card's surface
  /// with its light shade.
  TheoryCardTopicColors colors(Brightness brightness) => brightness == Brightness.light
      ? TheoryCardTopicColors(tint: _swatch.shade50, ink: _lightInk ?? _swatch.shade900)
      : TheoryCardTopicColors(
          tint: Color.alphaBlend(_swatch.shade800.withValues(alpha: 0.4), AppColors.darkSurface),
          ink: _swatch.shade100,
        );
}
