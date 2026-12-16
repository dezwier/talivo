import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the same card always gets the same art', () {
    for (final id in [0, 1, 7, 42, 1234567]) {
      expect(TheoryCardArt.choice(id), TheoryCardArt.choice(id));
    }
  });

  test('ids spread over every motif and palette; neighbours differ in both', () {
    final choices = [for (var id = 1; id <= 64; id++) TheoryCardArt.choice(id)];
    expect({for (final (motif, _) in choices) motif}, hasLength(TheoryCardArt.motifs));
    expect({for (final (_, palette) in choices) palette}, hasLength(TheoryCardArt.palettes));
    expect(choices.toSet(), hasLength(64), reason: '64 ids in a row all look different');
    for (var i = 1; i < choices.length; i++) {
      expect(choices[i].$1, isNot(choices[i - 1].$1));
      expect(choices[i].$2, isNot(choices[i - 1].$2));
    }
  });

  testWidgets('every motif paints at a wide and a short band without errors', (tester) async {
    for (final size in const [Size(340, 180), Size(340, 112), Size(700, 120)]) {
      for (var motif = 0; motif < TheoryCardArt.motifs; motif++) {
        await tester.pumpWidget(Center(
          child: SizedBox.fromSize(
            size: size,
            child: CustomPaint(painter: TheoryCardArtPainter(motif: motif, palette: motif)),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
