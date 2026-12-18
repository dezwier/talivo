import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What a theory card is about, from its category (the first part of its name): the label on its
/// hero ("Sounds · A1"), the colour of that label and of the key on the card's surface, and the
/// colours of its art ([palette]). An unknown category is plain [grammar].
enum TheoryCardTopic {
  // Each art palette is muted like the profile avatars' (kAvatarStylePalettes), its ground in the
  // topic's hue: a stop's cards share their colours.
  morphology(Colors.indigo, AvatarStylePalette(Color(0xFF3F4A86), Color(0xFFF2E8CF), Color(0xFF9DAAE0))),
  syntax(Colors.teal, AvatarStylePalette(Color(0xFF2E6A64), Color(0xFFF4F1DE), Color(0xFF8CCFC1))),
  phonology(Colors.deepPurple, AvatarStylePalette(Color(0xFF5E3A6E), Color(0xFFF2CC8F), Color(0xFFC6A6DD))),
  orthography(Colors.blue, AvatarStylePalette(Color(0xFF1D4E80), Color(0xFFE9C46A), Color(0xFFA8DADC))),
  lexiconSemantics(Colors.green, AvatarStylePalette(Color(0xFF2A4D3E), Color(0xFFD9C5A0), Color(0xFF7FB685))),
  discourse(Colors.deepOrange, AvatarStylePalette(Color(0xFFC8553D), Color(0xFFF6E7CB), Color(0xFF2D3047))),
  pragmatics(Colors.pink, AvatarStylePalette(Color(0xFFA84B6C), Color(0xFFF6E7CB), Color(0xFFF2B5C4))),
  // Amber's own dark shades are too light to read on white: a dark amber-brown instead.
  introduction(
    Colors.amber,
    AvatarStylePalette(Color(0xFFE0A458), Color(0xFF2B2D42), Color(0xFFFFF8E8)),
    lightInk: Color(0xFF6D4C00),
  ),
  grammar(Colors.blueGrey, AvatarStylePalette(Color(0xFF2F4858), Color(0xFFF2E8CF), Color(0xFF86BBD8)));

  const TheoryCardTopic(this._swatch, this.palette, {Color? lightInk}) : _lightInk = lightInk;

  final MaterialColor _swatch;
  final Color? _lightInk;

  /// The colours of the topic's card art ([TheoryCardArt]).
  final AvatarStylePalette palette;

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
