// ignore_for_file: avoid_print
//
// Generates the launcher icons, light and dark: the gold T alone (assets/images/
// app_logo_mark_transparant.png, without "alivo") on the cream of the light logo or the brown of
// the dark one.
//
// - iOS: one 1024 icon with a dark appearance (Assets.xcassets/AppIcon.appiconset); iOS 18 shows
//   the dark one in dark mode, earlier versions the light one. Xcode makes every size from it.
// - Android: adaptive icons, the T as the foreground over a background colour per theme
//   (values/ and values-night/), and square legacy icons for launchers without adaptive icons.
// - The store icon: assets/images/app_logo_launcher_square.png (light, 1024).
//
// Run from the app directory: dart run tool/generate_launcher_icons.dart

import 'dart:convert';
import 'dart:io';

import 'package:image/image.dart' as img;

const _markPath = 'assets/images/app_logo_mark_transparant.png';
const _storePath = 'assets/images/app_logo_launcher_square.png';
const _iosSet = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
const _res = 'android/app/src/main/res';

const _lightHex = '#FAF6EA';
const _darkHex = '#2B1B12';

/// The T's larger side, as a share of the icon: a square icon, and the adaptive foreground (whose
/// mask can be a circle of 66/108 of it).
const _squareScale = 0.62;
const _foregroundScale = 0.48;

const _densities = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432};

void main() async {
  final source = img.decodePng(await File(_markPath).readAsBytes());
  if (source == null) {
    print('Error: $_markPath not found or not a PNG. Run from the app directory.');
    exit(1);
  }
  final mark = _trim(source);

  // iOS: one icon, with a dark appearance.
  final iosDir = Directory(_iosSet);
  for (final old in iosDir.listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
    old.deleteSync();
  }
  _png('$_iosSet/Icon-App-1024x1024@1x.png', _square(mark, 1024, _lightHex));
  _png('$_iosSet/Icon-App-Dark-1024x1024@1x.png', _square(mark, 1024, _darkHex));
  File('$_iosSet/Contents.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
    'images': [
      {'filename': 'Icon-App-1024x1024@1x.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
      {
        'appearances': [
          {'appearance': 'luminosity', 'value': 'dark'},
        ],
        'filename': 'Icon-App-Dark-1024x1024@1x.png',
        'idiom': 'universal',
        'platform': 'ios',
        'size': '1024x1024',
      },
    ],
    'info': {'author': 'xcode', 'version': 1},
  }));

  // Android: the same T over each theme's background.
  for (final (night, hex) in [(false, _lightHex), (true, _darkHex)]) {
    for (final MapEntry(key: density, value: size) in _densities.entries) {
      final dir = '$_res/mipmap-${night ? 'night-' : ''}$density';
      Directory(dir).createSync(recursive: true);
      _png('$dir/ic_launcher_foreground.png', _onCanvas(mark, size, _foregroundScale, null));
      _png('$dir/ic_launcher.png', _square(mark, size, hex));
    }
    _launcherBackground('$_res/values${night ? '-night' : ''}/colors.xml', hex);
  }

  _png(_storePath, _square(mark, 1024, _lightHex));
  print('Done: iOS app icon (light, dark), Android launcher icons (day, night), store icon.');
}

/// The mark without its transparent margin.
img.Image _trim(img.Image source) {
  var (left, top, right, bottom) = (source.width, source.height, -1, -1);
  for (final p in source) {
    if (p.a == 0) continue;
    if (p.x < left) left = p.x;
    if (p.x > right) right = p.x;
    if (p.y < top) top = p.y;
    if (p.y > bottom) bottom = p.y;
  }
  return img.copyCrop(source, x: left, y: top, width: right - left + 1, height: bottom - top + 1);
}

/// An opaque square icon: no alpha channel (the App Store refuses an icon with one).
img.Image _square(img.Image mark, int size, String hex) =>
    _onCanvas(mark, size, _squareScale, hex).convert(numChannels: 3);

/// [mark] centred on a [size] canvas, its larger side [scale] of it, over [hex] (transparent when
/// null).
img.Image _onCanvas(img.Image mark, int size, double scale, String? hex) {
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  if (hex != null) img.fill(canvas, color: _color(hex));
  final longest = mark.width > mark.height ? mark.width : mark.height;
  final factor = size * scale / longest;
  final scaled = img.copyResize(
    mark,
    width: (mark.width * factor).round(),
    height: (mark.height * factor).round(),
    interpolation: img.Interpolation.cubic,
  );
  img.compositeImage(canvas, scaled, dstX: (size - scaled.width) ~/ 2, dstY: (size - scaled.height) ~/ 2);
  return canvas;
}

/// Sets ic_launcher_background in [path], keeping its other colours.
void _launcherBackground(String path, String hex) {
  final file = File(path);
  final xml = file.readAsStringSync();
  final pattern = RegExp(r'<color name="ic_launcher_background">#[0-9A-Fa-f]{6}</color>');
  if (!pattern.hasMatch(xml)) {
    print('Error: no ic_launcher_background in $path');
    exit(1);
  }
  file.writeAsStringSync(xml.replaceFirst(pattern, '<color name="ic_launcher_background">$hex</color>'));
}

img.ColorRgba8 _color(String hex) {
  final v = int.parse(hex.substring(1), radix: 16);
  return img.ColorRgba8((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF, 255);
}

void _png(String path, img.Image image) => File(path).writeAsBytesSync(img.encodePng(image));
