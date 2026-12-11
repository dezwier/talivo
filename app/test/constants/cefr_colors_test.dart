import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/constants/cefr_colors.dart';

void main() {
  const scheme = ColorScheme.light();

  test('each CEFR level has its own pastel; unknown tags fall back', () {
    final colors = [
      for (final level in const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'])
        cefrPastelBg(level, scheme),
    ];
    expect(colors.toSet(), hasLength(6));
    expect(cefrPastelBg(' b1 ', scheme), cefrPastelBg('B1', scheme));
    expect(cefrPastelBg('X', scheme), scheme.surfaceContainerHighest);
  });

  test('pastels get dark ink', () {
    expect(
      onCefrPastelBg(cefrPastelBg('A1', scheme), scheme),
      const Color(0xFF1C1B1F),
    );
  });
}
