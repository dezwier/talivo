import 'dart:io';
import 'dart:ui' as ui;

import 'package:archipelago/src/common_widgets/card_photo_glow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pixel at ([x], [y]) of [image] as (r, g, b).
Future<List<int>> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * image.width + x) * 4;
  return [data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)];
}

void main() {
  final photo = File('assets/images/cards.png').readAsBytesSync();

  test('the field has the card shape and is lighter behind the text', () async {
    final field = await CardPhotoGlowPainter.paint(
      'test-light',
      photo,
      aspect: 1.5,
      wash: Colors.white,
    );
    expect(field, isNotNull);
    expect(field!.width, CardPhotoGlowPainter.fieldWidth);
    expect(field.height, (CardPhotoGlowPainter.fieldWidth * 1.5).round());
    // Washed at least half way to white everywhere: dark text stays readable.
    for (final y in [0, field.height ~/ 2, field.height - 1]) {
      final px = await _pixel(field, field.width ~/ 2, y);
      expect(px.every((c) => c >= 127), isTrue, reason: 'row $y: $px');
    }
    expect(CardPhotoGlowPainter.cached('test-light'), same(field));
  });

  test('on a dark surface the field stays dark', () async {
    final field = await CardPhotoGlowPainter.paint(
      'test-dark',
      photo,
      aspect: 1.5,
      wash: const Color(0xFF1C1B1F),
    );
    final px = await _pixel(field!, field.width ~/ 2, field.height * 3 ~/ 4);
    expect(px.every((c) => c <= 160), isTrue, reason: '$px');
  });

  testWidgets('paints nothing without a photo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 200,
          height: 300,
          child: CardPhotoGlow(bytes: null, cacheKey: 'none'),
        ),
      ),
    );
    expect(find.byType(RawImage), findsNothing);
  });
}
