import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = TextStyle(fontSize: 20, fontWeight: FontWeight.w600);

  test('learningFontSizeFromLanguageScriptRows reads script_code', () {
    expect(
      learningFontSizeFromLanguageScriptRows(
        scriptCode: 'arabic',
        rows: [
          {'script_code': 'latin', 'learning_font_size': 1.2},
          {'script_code': 'arabic', 'learning_font_size': 1.35},
        ],
      ),
      closeTo(1.35, 0.0001),
    );
    expect(
      learningFontSizeFromLanguageScriptRows(
        scriptCode: 'latin',
        rows: const [
          {'script_code': 'latin', 'learning_font_size': 1.2},
        ],
      ),
      1.2,
    );
  });

  test('latin and latin_translit share learning_font_size row lookup', () {
    expect(
      learningFontSizeFromLanguageScriptRows(
        scriptCode: 'latin',
        rows: [
          {'script_code': 'latin_translit', 'learning_font_size': 1.3},
        ],
      ),
      closeTo(1.3, 0.0001),
    );
    expect(
      learningFontSizeFromLanguageScriptRows(
        scriptCode: 'latin_translit',
        rows: [
          {'script_code': 'latin', 'learning_font_size': 1.22},
        ],
      ),
      closeTo(1.22, 0.0001),
    );
  });

  test('textSpansForSingleScriptPhrase scales phrase from API learning_font_size', () {
    final spans = textSpansForSingleScriptPhrase(
      'مرحبا',
      base,
      scriptCode: 'arabic',
      learningFontSizeFromApi: 1.35,
    );
    expect(spans, hasLength(1));
    expect(spans.single.text, 'مرحبا');
    expect(spans.single.style?.fontSize, closeTo(20 * 1.35, 0.01));
  });

  test('learningFontSizeScale prefers API then cached language script rows', () {
    final rows = [
      {'script_code': 'kanji', 'learning_font_size': 1.38},
    ];
    expect(
      learningFontSizeScale(
        learningFontSizeFromApi: 1.99,
        scriptCode: 'kanji',
        fallbackLanguageScriptRows: rows,
      ),
      1.99,
    );
    expect(
      learningFontSizeScale(
        learningFontSizeFromApi: null,
        scriptCode: 'kanji',
        fallbackLanguageScriptRows: rows,
      ),
      closeTo(1.38, 0.0001),
    );
    expect(
      learningFontSizeScale(
        learningFontSizeFromApi: null,
        scriptCode: 'latin',
        fallbackLanguageScriptRows: rows,
      ),
      1.0,
    );
  });

  test('textSpansForSingleScriptPhrase uses learningFontSizeFromApi when set', () {
    final spans = textSpansForSingleScriptPhrase(
      '犬',
      base,
      scriptName: 'Kanji',
      scriptCode: 'kanji',
      learningFontSizeFromApi: 1.25,
    );
    expect(spans.single.style?.fontSize, closeTo(25.0, 0.01));
  });

  test('textSpansForLemmaScriptRows applies per-row learning_font_size', () {
    final rows = [
      (
        text: '犬',
        scriptName: 'Kanji',
        scriptCode: 'kanji',
        learningFontSize: 1.5,
      ),
      (
        text: 'neko',
        scriptName: 'Latin',
        scriptCode: 'latin',
        learningFontSize: null,
      ),
    ];
    final spans = textSpansForLemmaScriptRows(rows, base);
    expect(spans, hasLength(2));
    expect(spans[0].text, '犬');
    expect(spans[0].style?.fontSize, closeTo(30.0, 0.01));
    expect(spans[1].text, 'neko');
    expect(spans[1].style?.fontSize, 20);
  });

  test('a Tengwar phrase is drawn in Tengwar letters, unscaled', () {
    final spans = textSpansForSingleScriptPhrase(
      'Mellon',
      base,
      scriptCode: 'tengwar',
      learningFontSizeFromApi: 1.35,
    );
    expect(spans.single.text, transcribeToTengwar('Mellon'));
    expect(spans.single.text, isNot('Mellon'));
    expect(spans.single.style?.fontFamily, kTengwarFontFamily);
    expect(spans.single.style?.fontSize, 20);
  });

  test('Latin beside Tengwar stays Latin', () {
    final spans = textSpansForLemmaScriptRows(
      [
        (text: 'Mellon', scriptName: 'Latin', scriptCode: 'latin', learningFontSize: 1.0),
        (text: 'Mellon', scriptName: 'Tengwar', scriptCode: 'tengwar', learningFontSize: 1.0),
      ],
      base,
    );
    expect(spans[0].text, 'Mellon');
    expect(spans[0].style?.fontFamily, isNull);
    expect(spans[1].text, textForScript('Mellon', 'tengwar'));
    expect(spans[1].style?.fontFamily, kTengwarFontFamily);
  });

  test('scriptMetaFromLemmaJson reads script_name and script_code', () {
    final m = scriptMetaFromLemmaJson({
      'script_name': 'Thai',
      'script_code': 'thai',
    });
    expect(m.scriptName, 'Thai');
    expect(m.scriptCode, 'thai');
    expect(m.learningFontSize, isNull);
  });

  test('scriptMetaFromLemmaJson reads learning_font_size', () {
    final m = scriptMetaFromLemmaJson({
      'script_name': 'Kanji',
      'script_code': 'kanji',
      'learning_font_size': 1.42,
    });
    expect(m.learningFontSize, closeTo(1.42, 0.0001));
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

  test('lemmaEntryKindAllowsLearningScriptDbFontSizing is true only for word', () {
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing('word'), isTrue);
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing('WORD'), isTrue);
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing(' phrase '), isFalse);
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing('sentence'), isFalse);
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing(null), isFalse);
    expect(lemmaEntryKindAllowsLearningScriptDbFontSizing(''), isFalse);
  });

  test('entryKindFromLemmaJson reads entry_kind', () {
    expect(entryKindFromLemmaJson(null), isNull);
    expect(entryKindFromLemmaJson({}), isNull);
    expect(
      entryKindFromLemmaJson({'entry_kind': 'phrase'}),
      'phrase',
    );
    expect(
      entryKindFromLemmaJson({'entry_kind': '  word  '}),
      'word',
    );
  });

  test('applyLearningScriptDbFontSizingForLemma requires word entry_kind', () {
    expect(
      applyLearningScriptDbFontSizingForLemma(
        lemmaLanguageCode: 'ja',
        sessionLearningLanguageCode: 'ja',
        entryKind: 'word',
      ),
      isTrue,
    );
    expect(
      applyLearningScriptDbFontSizingForLemma(
        lemmaLanguageCode: 'ja',
        sessionLearningLanguageCode: 'ja',
        entryKind: 'phrase',
      ),
      isFalse,
    );
    expect(
      applyLearningScriptDbFontSizingForLemma(
        lemmaLanguageCode: 'ja',
        sessionLearningLanguageCode: 'ja',
        entryKind: null,
      ),
      isFalse,
    );
    expect(
      applyLearningScriptDbFontSizingForLemma(
        lemmaLanguageCode: 'ja',
        sessionLearningLanguageCode: 'nl',
        entryKind: 'word',
      ),
      isFalse,
    );
  });

  test('textSpansForSingleScriptPhrase applyDbScriptSizing false uses multiplier 1', () {
    final spans = textSpansForSingleScriptPhrase(
      'مرحبا',
      base,
      learningFontSizeFromApi: 1.35,
      applyDbScriptSizing: false,
    );
    expect(spans.single.style?.fontSize, 20);
  });

  test('learningFontSizeScaleForLemma floors values below 1.2 from cached rows', () {
    const ctx = LearningFontSizingContext(
      sessionLearningLanguageCode: 'jp',
      sessionNativeLanguageCode: 'nl',
      learningLanguageScripts: [
        {'script_code': 'hiragana', 'learning_font_size': 1.12},
      ],
      nativeLanguageScripts: [
        {'script_code': 'latin'},
      ],
    );
    expect(
      learningFontSizeScaleForLemma(
        scriptCode: 'hiragana',
        sizingContext: ctx,
      ),
      kMinimumTunedLearningScriptFontScale,
    );
  });

  test('learningFontSizeScaleForLemma skips single-script shared with native', () {
    const ctx = LearningFontSizingContext(
      sessionLearningLanguageCode: 'it',
      sessionNativeLanguageCode: 'nl',
      learningLanguageScripts: [
        {'script_code': 'latin'},
      ],
      nativeLanguageScripts: [
        {'script_code': 'latin'},
      ],
    );
    expect(
      learningFontSizeScaleForLemma(
        learningFontSizeFromApi: 1.5,
        scriptCode: 'latin',
        sizingContext: ctx,
      ),
      1.0,
    );
  });

  test('learningFontSizeScaleForLemma skips when native uses latin_translit only', () {
    const ctx = LearningFontSizingContext(
      sessionLearningLanguageCode: 'it',
      sessionNativeLanguageCode: 'nl',
      learningLanguageScripts: [
        {'script_code': 'latin'},
      ],
      nativeLanguageScripts: [
        {'script_code': 'latin_translit'},
      ],
    );
    expect(
      learningFontSizeScaleForLemma(
        learningFontSizeFromApi: 1.5,
        scriptCode: 'latin',
        sizingContext: ctx,
      ),
      1.0,
    );
  });

  test('learningFontSizeScaleForLemma does not skip multi-script native', () {
    const ctx = LearningFontSizingContext(
      sessionLearningLanguageCode: 'it',
      sessionNativeLanguageCode: 'jp',
      learningLanguageScripts: [
        {'script_code': 'latin', 'learning_font_size': 1.25},
      ],
      nativeLanguageScripts: [
        {'script_code': 'latin_translit', 'learning_font_size': 1.2},
        {'script_code': 'hiragana', 'learning_font_size': 1.2},
      ],
    );
    expect(
      learningFontSizeScaleForLemma(
        learningFontSizeFromApi: null,
        scriptCode: 'latin',
        sizingContext: ctx,
      ),
      closeTo(1.25, 0.001),
    );
  });

  test('Latin-only native skips latin_translit even if learning is multi-script', () {
    const ctx = LearningFontSizingContext(
      sessionLearningLanguageCode: 'jp',
      sessionNativeLanguageCode: 'en',
      learningLanguageScripts: [
        {'script_code': 'latin_translit', 'learning_font_size': 1.3},
        {'script_code': 'hiragana', 'learning_font_size': 1.2},
        {'script_code': 'kanji', 'learning_font_size': 1.38},
      ],
      nativeLanguageScripts: [
        {'script_code': 'latin', 'learning_font_size': 1.2},
      ],
    );
    expect(
      learningFontSizeScaleForLemma(
        learningFontSizeFromApi: 1.3,
        scriptCode: 'latin_translit',
        sizingContext: ctx,
      ),
      1.0,
    );
  });

  test('running Elvish text is drawn in Tengwar on any card, other languages as written', () {
    expect(proseScriptCode('ev', 'latin'), kTengwarScriptCode);
    expect(proseScriptCode('EV'), kTengwarScriptCode);
    expect(proseScriptCode('ja', 'kanji'), 'kanji');
    expect(proseScriptCode('nl'), isNull);
  });
}
