// ignore_for_file: avoid_print
//
// Generates Android adaptive launcher icons with separate light/dark foregrounds.
// Foreground: full Talivo wordmark (T + alivo) on transparent background.
// Background: solid theme color so the system mask shows the wordmark.
//
// Run from app directory: dart run tool/generate_android_launcher_day_night.dart

import 'dart:io';

import 'package:image/image.dart' as img;

const String _lightPath = 'assets/images/app_logo_light.jpeg';
const String _darkPath = 'assets/images/app_logo_dark.jpeg';
const String _resBase = 'android/app/src/main/res';

const String _lightBackgroundHex = '#F2FAEF';
const String _darkBackgroundHex = '#1B1F28';

// Adaptive foreground layer sizes (Android standard).
const Map<String, int> _mipmapDensities = {
  'mipmap-mdpi': 108,
  'mipmap-hdpi': 162,
  'mipmap-xhdpi': 216,
  'mipmap-xxhdpi': 324,
  'mipmap-xxxhdpi': 432,
};

const Map<String, int> _nightMipmapDensities = {
  'mipmap-night-mdpi': 108,
  'mipmap-night-hdpi': 162,
  'mipmap-night-xhdpi': 216,
  'mipmap-night-xxhdpi': 324,
  'mipmap-night-xxxhdpi': 432,
};

void main() async {
  final lightFile = File(_lightPath);
  final darkFile = File(_darkPath);
  if (!lightFile.existsSync() || !darkFile.existsSync()) {
    print('Error: logo JPEGs not found under assets/images/. Run from app/.');
    exit(1);
  }

  final lightImage = img.decodeImage(await lightFile.readAsBytes());
  final darkImage = img.decodeImage(await darkFile.readAsBytes());
  if (lightImage == null || darkImage == null) {
    print('Error: Could not decode logo JPEGs.');
    exit(1);
  }

  await _removeLegacyDrawableIcons();
  await _writeAdaptiveIconXml();
  await _writeBackgroundColors();

  for (final entry in _mipmapDensities.entries) {
    await _writeForeground(entry.key, entry.value, lightImage, _lightBackgroundHex);
    await _writeLegacyIcon(entry.key, entry.value, lightImage, _lightBackgroundHex);
  }

  for (final entry in _nightMipmapDensities.entries) {
    await _writeForeground(entry.key, entry.value, darkImage, _darkBackgroundHex);
    await _writeLegacyIcon(entry.key, entry.value, darkImage, _darkBackgroundHex);
  }

  print('Done. Android adaptive launcher icons generated under $_resBase.');
  print('Manifest should use android:icon="@mipmap/ic_launcher".');
}

Future<void> _removeLegacyDrawableIcons() async {
  final drawableDirs = Directory(_resBase).listSync().whereType<Directory>();
  for (final dir in drawableDirs) {
    final name = dir.path.split('/').last;
    if (!name.startsWith('drawable')) continue;
    final legacy = File('${dir.path}/ic_launcher.png');
    if (legacy.existsSync()) {
      await legacy.delete();
      print('Removed legacy ${legacy.path}');
    }
  }
}

Future<void> _writeAdaptiveIconXml() async {
  const xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
''';

  for (final dirName in ['mipmap-anydpi-v26']) {
    final dir = Directory('$_resBase/$dirName');
    await dir.create(recursive: true);
    for (final fileName in ['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(xml);
      print('Wrote ${file.path}');
    }
  }
}

Future<void> _writeBackgroundColors() async {
  await _upsertColor(
    '$_resBase/values/colors.xml',
    isNight: false,
    backgroundHex: _lightBackgroundHex,
  );
  await _upsertColor(
    '$_resBase/values-night/colors.xml',
    isNight: true,
    backgroundHex: _darkBackgroundHex,
  );
}

Future<void> _upsertColor(
  String path, {
  required bool isNight,
  required String backgroundHex,
}) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  final launchColor = isNight ? '#121212' : '#F5F5F5';
  final contents = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Theme background for launch splash (${isNight ? 'dark' : 'light'}). Matches Flutter AppColors. -->
    <color name="launch_background_color">$launchColor</color>
    <color name="ic_launcher_background">$backgroundHex</color>
</resources>
''';
  await file.writeAsString(contents);
  print('Wrote $path');
}

Future<void> _writeForeground(
  String folder,
  int size,
  img.Image source,
  String backgroundHex,
) async {
  final dir = Directory('$_resBase/$folder');
  await dir.create(recursive: true);
  final foreground = _buildAdaptiveForeground(source, size, backgroundHex);
  final outFile = File('${dir.path}/ic_launcher_foreground.png');
  await outFile.writeAsBytes(img.encodePng(foreground));
  print('Wrote ${outFile.path} (${size}px foreground)');
}

Future<void> _writeLegacyIcon(
  String folder,
  int size,
  img.Image source,
  String backgroundHex,
) async {
  final dir = Directory('$_resBase/$folder');
  await dir.create(recursive: true);
  final icon = _buildLegacyIcon(source, size, backgroundHex);
  final outFile = File('${dir.path}/ic_launcher.png');
  await outFile.writeAsBytes(img.encodePng(icon));
  print('Wrote ${outFile.path} (${size}px legacy)');
}

img.Image _buildAdaptiveForeground(
  img.Image source,
  int size,
  String backgroundHex,
) {
  final rgba = _parseHexColor(backgroundHex);
  final keyed = _keyBackgroundToTransparent(source, rgba);
  return _fitForegroundInCanvas(keyed, size, contentScale: 0.68);
}

img.Image _buildLegacyIcon(
  img.Image source,
  int size,
  String backgroundHex,
) {
  final rgba = _parseHexColor(backgroundHex);
  final keyed = _keyBackgroundToTransparent(source, rgba);
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  img.fill(canvas, color: rgba);
  final foreground = _fitForegroundInCanvas(keyed, size, contentScale: 0.72);
  img.compositeImage(canvas, foreground, dstX: 0, dstY: 0);
  return canvas;
}

img.Image _fitForegroundInCanvas(
  img.Image source,
  int size, {
  required double contentScale,
}) {
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  final target = (size * contentScale).round();
  final scale = target / (source.width < source.height ? source.width : source.height);
  final w = (source.width * scale).round();
  final h = (source.height * scale).round();
  final scaled = img.copyResize(
    source,
    width: w,
    height: h,
    interpolation: img.Interpolation.cubic,
  );
  final x = (size - scaled.width) ~/ 2;
  final y = (size - scaled.height) ~/ 2;
  img.compositeImage(canvas, scaled, dstX: x, dstY: y);
  return canvas;
}

img.Image _keyBackgroundToTransparent(img.Image source, img.ColorRgba8 bg) {
  final out = img.Image(width: source.width, height: source.height, numChannels: 4);
  const tolerance = 42;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final pixel = source.getPixel(x, y);
      final r = pixel.r.toInt();
      final g = pixel.g.toInt();
      final b = pixel.b.toInt();
      final distance = _colorDistance(
        r,
        g,
        b,
        bg.r.toInt(),
        bg.g.toInt(),
        bg.b.toInt(),
      );
      if (distance <= tolerance) {
        out.setPixelRgba(x, y, 0, 0, 0, 0);
      } else {
        out.setPixelRgba(x, y, r, g, b, 255);
      }
    }
  }
  return out;
}

int _colorDistance(int r1, int g1, int b1, int r2, int g2, int b2) {
  final dr = r1 - r2;
  final dg = g1 - g2;
  final db = b1 - b2;
  return (dr * dr + dg * dg + db * db) ~/ 3;
}

img.ColorRgba8 _parseHexColor(String hex) {
  final cleaned = hex.replaceAll('#', '');
  final value = int.parse(cleaned, radix: 16);
  return img.ColorRgba8(
    (value >> 16) & 0xFF,
    (value >> 8) & 0xFF,
    value & 0xFF,
    255,
  );
}
