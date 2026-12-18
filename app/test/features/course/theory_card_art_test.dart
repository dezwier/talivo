import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the same card always gets the same art', () {
    for (final id in [0, 1, 7, 42, 1234567]) {
      expect(TheoryCardArt.choice(id), TheoryCardArt.choice(id));
    }
  });

  test('ids spread over every motif; 16 in a row of a topic all look different; neighbours differ', () {
    final choices = [for (var id = 1; id <= 16; id++) TheoryCardArt.choice(id)];
    expect({for (final (motif, _) in choices) motif}, hasLength(TheoryCardArt.motifs));
    expect(choices.toSet(), hasLength(16));
    for (var i = 1; i < choices.length; i++) {
      expect(choices[i].$1, isNot(choices[i - 1].$1));
    }
  });

  test('a topic\'s cards share its ground; each topic has its own', () {
    for (final topic in TheoryCardTopic.values) {
      for (var id = 1; id <= 16; id++) {
        expect(TheoryCardArt.paletteOf(id, topic).background, topic.palette.background);
      }
    }
    expect({for (final t in TheoryCardTopic.values) t.palette.background}, hasLength(TheoryCardTopic.values.length));
  });

  testWidgets('every motif paints at a wide and a short band without errors, faded or not', (tester) async {
    for (final size in const [Size(340, 180), Size(340, 112), Size(700, 120)]) {
      for (var motif = 0; motif < TheoryCardArt.motifs; motif++) {
        final topic = TheoryCardTopic.values[motif % TheoryCardTopic.values.length];
        await tester.pumpWidget(Center(
          child: SizedBox.fromSize(
            size: size,
            child: TheoryCardArt(seed: motif, topic: topic, fade: motif.isEven ? 0.4 : 0),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
