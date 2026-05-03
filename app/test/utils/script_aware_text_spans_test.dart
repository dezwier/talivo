import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = TextStyle(fontSize: 20, fontWeight: FontWeight.w600);

  test('scriptFontSizeMultiplier uses Script.name', () {
    expect(
      scriptFontSizeMultiplier(scriptName: 'Arabic'),
      kScriptFontSizeMultipliers['Arabic'],
    );
    expect(scriptFontSizeMultiplier(scriptName: 'Latin'), 1.0);
  });

  test('scriptFontSizeMultiplier resolves script_code to DB name', () {
    expect(
      scriptFontSizeMultiplier(scriptCode: 'arabic'),
      kScriptFontSizeMultipliers['Arabic'],
    );
    expect(
      scriptFontSizeMultiplier(scriptCode: 'kanji'),
      kScriptFontSizeMultipliers['Kanji'],
    );
    expect(
      scriptFontSizeMultiplier(scriptCode: 'han_simplified'),
      kScriptFontSizeMultipliers['Chinese Simplified'],
    );
    expect(
      scriptFontSizeMultiplier(scriptName: 'Chinese Traditional'),
      kScriptFontSizeMultipliers['Chinese Traditional'],
    );
  });

  test('textSpansForSingleScriptPhrase scales whole phrase by DB script', () {
    final spans = textSpansForSingleScriptPhrase(
      'مرحبا',
      base,
      scriptName: 'Arabic',
    );
    expect(spans, hasLength(1));
    expect(spans.single.text, 'مرحبا');
    expect(
      spans.single.style?.fontSize,
      closeTo(20 * kScriptFontSizeMultipliers['Arabic']!, 0.01),
    );
  });

  test('textSpansForLemmaScriptRows applies per-row multipliers', () {
    final rows = [
      (text: '犬', scriptName: 'Kanji', scriptCode: 'kanji'),
      (text: 'neko', scriptName: 'Latin', scriptCode: 'latin'),
    ];
    final spans = textSpansForLemmaScriptRows(rows, base);
    expect(spans, hasLength(2));
    expect(spans[0].text, '犬');
    expect(
      spans[0].style?.fontSize,
      closeTo(20 * kScriptFontSizeMultipliers['Kanji']!, 0.01),
    );
    expect(spans[1].text, 'neko');
    expect(spans[1].style?.fontSize, 20);
  });

  test('useTengwarFont disables scaling', () {
    final spans = textSpansForSingleScriptPhrase(
      'x',
      base,
      scriptName: 'Arabic',
      useTengwarFont: true,
    );
    expect(spans.single.style?.fontSize, 20);
  });

  test('scriptMetaFromLemmaJson reads script_name and script_code', () {
    final m = scriptMetaFromLemmaJson({
      'script_name': 'Thai',
      'script_code': 'thai',
    });
    expect(m.scriptName, 'Thai');
    expect(m.scriptCode, 'thai');
  });

  test('scriptScaledLemmaTextStyle empty script uses multiplier 1', () {
    final s = scriptScaledLemmaTextStyle(base, scriptName: '', scriptCode: '');
    expect(s.fontSize, 20);
  });

  test('applyDbScriptFontSizingForLemma is true only for session learning match', () {
    expect(applyDbScriptFontSizingForLemma('ja', 'ja'), isTrue);
    expect(applyDbScriptFontSizingForLemma('JA', 'ja'), isTrue);
    expect(applyDbScriptFontSizingForLemma('ja', 'nl'), isFalse);
    expect(applyDbScriptFontSizingForLemma('ja', null), isFalse);
    expect(applyDbScriptFontSizingForLemma('ja', ''), isFalse);
    expect(applyDbScriptFontSizingForLemma('ja', '   '), isFalse);
  });

  test('textSpansForSingleScriptPhrase applyDbScriptSizing false uses multiplier 1', () {
    final spans = textSpansForSingleScriptPhrase(
      'مرحبا',
      base,
      scriptName: 'Arabic',
      applyDbScriptSizing: false,
    );
    expect(spans.single.style?.fontSize, 20);
  });
}
