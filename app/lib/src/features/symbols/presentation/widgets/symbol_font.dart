import 'package:flutter/painting.dart';

import 'package:archipelago/src/constants/app_typography.dart';

/// [style] in the font the app sets words in, so a symbol looks on its card as it does in a
/// word. The font has Latin, Greek and Cyrillic; any other script falls back to the system's
/// font for it, which is also what its words are drawn in.
TextStyle symbolFont(TextStyle style) =>
    style.copyWith(fontFamily: AppTypography.wordFontFamily);
