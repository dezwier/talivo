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
    expect((spans[1] as TextSpan).style?.decoration, TextDecoration.lineThrough);
    expect((spans[2] as TextSpan).style?.color, Colors.green);
  });

  test('groups a run of consecutive mismatches into two spans', () {
    final spans = buildGroupedClozeDiffSpans(
      input: 'QQQ',
      expected: 'ABC',
      matchStyle: base,
      wrongSpanStyle: wrong,
      correctionSpanStyle: correction,
    );

    expect(spans, hasLength(2));
    expect((spans[0] as TextSpan).text, 'QQQ');
    expect((spans[1] as TextSpan).text, 'ABC');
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

  test('sentence stays aligned when one word length differs (che vs quando)', () {
    const expectedPhrase =
        'Ci piace quando il sushi viene servito su una barchetta';
    const inputPhrase =
        'Ci piace che il sushi viene servito su una barchetta';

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
        if (s is TextSpan &&
            s.style?.color == Colors.green &&
            s.text != null)
          s.text!,
    ];
    expect(greens, ['quando']);

    final hinted =
        clozeHintReplaceFirstDifference(inputPhrase, expectedPhrase);
    expect(hinted, equals(expectedPhrase));
  });
}
