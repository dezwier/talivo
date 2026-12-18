import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart' show Avatars;

import 'package:archipelago/src/common_widgets/avatar_png.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an avatar for the tab bar is a round PNG of the given size', () async {
    final png = await avatarPng('a07', seed: 'u1', pixels: 96);
    final image = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
    expect([image.width, image.height], [96, 96]);
    final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int alphaAt(int x, int y) => pixels.getUint8((y * 96 + x) * 4 + 3);
    expect(alphaAt(0, 0), 0, reason: 'outside the circle');
    expect(alphaAt(95, 95), 0, reason: 'outside the circle');
    expect(alphaAt(48, 48), 255, reason: 'the avatar itself');
  });

  test('an avatar is drawn once, and no avatar picked falls back as LfdAvatar does', () async {
    final picked = await avatarPng(null, seed: 'u1', pixels: 96);
    final fallback = await avatarPng(Avatars.fallbackFor('u1'), seed: 'other', pixels: 96);
    expect(identical(picked, fallback), isTrue);
  });
}
