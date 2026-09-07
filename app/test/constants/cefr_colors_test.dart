import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/constants/cefr_colors.dart';

void main() {
  const scheme = ColorScheme.light();

  test('skill levels reuse the CEFR pastel pairs', () {
    expect(skillLevelPastelBg(1, scheme), cefrPastelBg('A1', scheme));
    expect(skillLevelPastelBg(10, scheme), cefrPastelBg('A1', scheme));
    expect(skillLevelPastelBg(11, scheme), cefrPastelBg('A2', scheme));
    expect(skillLevelPastelBg(20, scheme), cefrPastelBg('A2', scheme));
    expect(skillLevelPastelBg(21, scheme), cefrPastelBg('B1', scheme));
    expect(skillLevelPastelBg(30, scheme), cefrPastelBg('B1', scheme));
    expect(skillLevelPastelBg(31, scheme), cefrPastelBg('B2', scheme));
    expect(skillLevelPastelBg(40, scheme), cefrPastelBg('B2', scheme));
    expect(skillLevelPastelBg(41, scheme), cefrPastelBg('C1', scheme));
    expect(skillLevelPastelBg(50, scheme), cefrPastelBg('C1', scheme));
    expect(skillLevelPastelBg(51, scheme), cefrPastelBg('C2', scheme));
    expect(skillLevelPastelBg(99, scheme), cefrPastelBg('C2', scheme));
  });
}
