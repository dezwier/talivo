import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the same seed always places the same shapes', () {
    const size = Size(400, 6000);
    for (final seed in [0, 1, 5, 42]) {
      expect(AvatarStyleBackdropPainter.column(seed, size), AvatarStyleBackdropPainter.column(seed, size));
    }
  });

  test('other seeds place other shapes', () {
    const size = Size(400, 3000);
    final columns = {for (var seed = 0; seed < 6; seed++) AvatarStyleBackdropPainter.column(seed, size).toString()};
    expect(columns, hasLength(6));
  });

  test('a tall column has shapes from top to bottom, calm: one at a time, sides taking turns', () {
    const size = Size(400, 6000);
    final shapes = AvatarStyleBackdropPainter.column(3, size);
    expect(shapes.first.y, lessThan(size.width));
    expect(shapes.last.y, greaterThan(size.height - 1.5 * size.width));
    for (var i = 1; i < shapes.length; i++) {
      final gap = shapes[i].y - shapes[i - 1].y;
      expect(gap, greaterThan(0.8 * size.width), reason: 'not crowded');
      expect(gap, lessThan(1.5 * size.width), reason: 'no long bare stretch');
      expect(shapes[i].left, isNot(shapes[i - 1].left), reason: 'left and right take turns');
      expect(shapes[i].motif, isNot(shapes[i - 1].motif), reason: 'neighbours differ');
    }
  });

  test('a wide box gets one band motif, like the theory card art', () {
    expect(AvatarStyleArt.choice(9), AvatarStyleArt.choice(9));
    final choices = {for (var seed = 1; seed <= 64; seed++) AvatarStyleArt.choice(seed)};
    expect(choices, hasLength(64));
  });

  testWidgets('paints wide, square and very tall boxes in every palette without errors', (tester) async {
    for (final size in const [Size(360, 180), Size(360, 360), Size(400, 6000), Size(320, 12000)]) {
      for (var palette = 0; palette < kAvatarStylePalettes.length; palette++) {
        await tester.pumpWidget(Center(
          child: SizedBox.fromSize(
            size: size,
            child: AvatarStyleBackdrop(seed: palette * 7, palette: palette),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });

  test('repaints only when the seed or palette change', () {
    const a = AvatarStyleBackdropPainter(seed: 1, palette: 2);
    expect(a.shouldRepaint(const AvatarStyleBackdropPainter(seed: 1, palette: 2)), isFalse);
    expect(a.shouldRepaint(const AvatarStyleBackdropPainter(seed: 2, palette: 2)), isTrue);
    expect(a.shouldRepaint(const AvatarStyleBackdropPainter(seed: 1, palette: 3)), isTrue);
  });
}
