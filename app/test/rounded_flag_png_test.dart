import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/rounded_flag_png.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'a flag for the tab bar gets transparent rounded corners and keeps its size',
      () async {
    final source =
        (await rootBundle.load('assets/languages/it.png')).buffer.asUint8List();
    final png = await roundedFlagPng(source);

    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    expect([image.width, image.height], [128, 85]);
    final pixels =
        (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int alphaAt(int x, int y) => pixels.getUint8((y * image.width + x) * 4 + 3);
    expect(alphaAt(0, 0), 0, reason: 'top left corner cut');
    expect(alphaAt(image.width - 1, image.height - 1), 0,
        reason: 'bottom right corner cut');
    expect(alphaAt(image.width ~/ 2, image.height ~/ 2), 255,
        reason: 'the flag itself stays');
    expect(alphaAt(image.width ~/ 2, 0), 255,
        reason: 'the top edge between corners stays');
  });

  test('the rounded flag is made once per language', () async {
    final source =
        (await rootBundle.load('assets/languages/it.png')).buffer.asUint8List();
    final first = await roundedFlagPng(source, cacheKey: 'it');
    final second = await roundedFlagPng(Uint8List(0), cacheKey: 'it');
    expect(identical(first, second), isTrue);
  });
}
