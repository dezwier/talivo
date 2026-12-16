import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = TextStyle(fontSize: 16);
  const wrong = TextStyle(
    fontSize: 16,
    color: Colors.red,
    decoration: TextDecoration.lineThrough,
  );
  const correction = TextStyle(
    fontSize: 16,
    color: Colors.green,
    fontWeight: FontWeight.w600,
  );

  test('middle mismatch is one wrong span and one correction span', () {
    final spans = buildGroupedClozeDiffSpans(
      input: 'abc',
      expected: 'axc',
      matchStyle: base,
      wrongSpanStyle: wrong,
      correctionSpanStyle: correction,
    );

    expect(spans, hasLength(4));
    expect((spans[0] as TextSpan).text, 'a');
    expect((spans[1] as TextSpan).text, 'b');
    expect((spans[2] as TextSpan).text, 'x');
    expect((spans[3] as TextSpan).text, 'c');
    expect(
        (spans[1] as TextSpan).style?.decoration, TextDecoration.lineThrough);
    expect((spans[2] as TextSpan).style?.color, Colors.green);
  });

  List<String> texts(List<InlineSpan> spans) =>
      [for (final s in spans) (s as TextSpan).text!];
  List<String> struck(List<InlineSpan> spans) => [
        for (final s in spans)
          if ((s as TextSpan).style?.decoration == TextDecoration.lineThrough)
            s.text!,
      ];
  List<InlineSpan> diff(String input, String expected) =>
      buildGroupedClozeDiffSpans(
        input: input,
        expected: expected,
        matchStyle: base,
        wrongSpanStyle: wrong,
        correctionSpanStyle: correction,
      );

  test('a different word is struck through whole, the right one after it', () {
    expect(texts(diff('QQQ', 'ABC')), ['QQQ', ' ', 'ABC']);
    expect(struck(diff('QQQ', 'ABC')), ['QQQ']);
    // More than two letters off: no letter-by-letter correction.
    expect(
        texts(diff('Pariestais', 'Kartais')), ['Pariestais', ' ', 'Kartais']);
  });

  test('one or two letters off are corrected in place', () {
    // One letter swapped for another.
    expect(texts(diff('Kertais', 'Kartais')), ['K', 'e', 'a', 'rtais']);
    // Two letters missing.
    expect(texts(diff('Kartis', 'Kartais')).join(), 'Kartais');
    expect(struck(diff('Kartis', 'Kartais')), isEmpty);
    expect(clozeWordNeedsOnlyLetterCorrection('Karts', 'Kartais'), isTrue);
    expect(clozeWordNeedsOnlyLetterCorrection('Kar', 'Kartais'), isFalse);
    // A two-letter word with both letters wrong is a different word.
    expect(clozeWordNeedsOnlyLetterCorrection('at', 'is'), isFalse);
    // Accents do not count as a letter off.
    expect(clozeLetterEditDistance('café', 'cafe'), 0);
  });

  test('in a sentence each wrong word follows the same rule', () {
    final spans = diff('Ci piace quanto il sushi', 'Ci piace quando il sushi');
    expect(struck(spans), ['t']);
    expect(texts(spans).join(), contains('quan'));
  });

  test('groups consecutive matches into one span', () {
    final spans = buildGroupedClozeDiffSpans(
      input: 'hello',
      expected: 'hello',
      matchStyle: base,
      wrongSpanStyle: wrong,
      correctionSpanStyle: correction,
    );

    expect(spans, hasLength(1));
    expect((spans[0] as TextSpan).text, 'hello');
  });

  test('sentence stays aligned when one word length differs (che vs quando)',
      () {
    const expectedPhrase =
        'Ci piace quando il sushi viene servito su una barchetta';
    const inputPhrase = 'Ci piace che il sushi viene servito su una barchetta';

    final spans = buildGroupedClozeDiffSpans(
      input: inputPhrase,
      expected: expectedPhrase,
      matchStyle: base,
      wrongSpanStyle: wrong,
      correctionSpanStyle: correction,
    );

    final texts = <String>[
      for (final s in spans)
        if (s is TextSpan && s.text != null) s.text!,
    ];

    expect(texts, contains('che'));
    expect(texts, contains('quando'));

    final struck = [
      for (final s in spans)
        if (s is TextSpan &&
            s.style?.decoration == TextDecoration.lineThrough &&
            s.text != null)
          s.text!,
    ];
    expect(struck, ['che']);

    final greens = [
      for (final s in spans)
        if (s is TextSpan && s.style?.color == Colors.green && s.text != null)
          s.text!,
    ];
    expect(greens, ['quando']);

    final hinted = clozeHintReplaceFirstDifference(inputPhrase, expectedPhrase);
    expect(hinted, equals(expectedPhrase));
  });
}
