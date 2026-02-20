// ignore_for_file: avoid_print
//
// Generates Android launcher icons for light and dark theme from app logos.
// Light icon is used in drawable-*; dark icon in drawable-night-* so the system
// picks the correct one based on device theme.
//
// Run from app directory: dart run tool/generate_android_launcher_day_night.dart
//
// Then run: dart run flutter_launcher_icons (for iOS and for initial mipmap if needed).
// Android manifest should use @drawable/ic_launcher.

import 'dart:io';

import 'package:image/image.dart' as img;

const String _lightPath = 'assets/images/app_logo_light.jpeg';
const String _darkPath = 'assets/images/app_logo_dark.jpeg';
const String _resBase = 'android/app/src/main/res';

// Density folders and their launcher icon size in px (Android standard)
const Map<String, int> _densities = {
  'drawable-mdpi': 48,
  'drawable-hdpi': 72,
  'drawable-xhdpi': 96,
  'drawable-xxhdpi': 144,
  'drawable-xxxhdpi': 192,
};

const Map<String, int> _nightDensities = {
  'drawable-night-mdpi': 48,
  'drawable-night-hdpi': 72,
  'drawable-night-xhdpi': 96,
  'drawable-night-xxhdpi': 144,
  'drawable-night-xxxhdpi': 192,
};

void main() async {
  final lightFile = File(_lightPath);
  final darkFile = File(_darkPath);
  if (!lightFile.existsSync()) {
    print('Error: $_lightPath not found');
    exit(1);
  }
  if (!darkFile.existsSync()) {
    print('Error: $_darkPath not found');
    exit(1);
  }

  final lightBytes = await lightFile.readAsBytes();
  final darkBytes = await darkFile.readAsBytes();
  final lightImage = img.decodeImage(lightBytes);
  final darkImage = img.decodeImage(darkBytes);
  if (lightImage == null) {
    print('Error: Could not decode $_lightPath');
    exit(1);
  }
  if (darkImage == null) {
    print('Error: Could not decode $_darkPath');
    exit(1);
  }

  for (final entry in _densities.entries) {
    final dir = Directory('$_resBase/${entry.key}');
    await dir.create(recursive: true);
    final outFile = File('${dir.path}/ic_launcher.png');
    await outFile.writeAsBytes(_resizeToSquareCover(lightImage, entry.value));
    print('Wrote ${entry.key}/ic_launcher.png (${entry.value}px)');
  }

  for (final entry in _nightDensities.entries) {
    final dir = Directory('$_resBase/${entry.key}');
    await dir.create(recursive: true);
    final outFile = File('${dir.path}/ic_launcher.png');
    await outFile.writeAsBytes(_resizeToSquareCover(darkImage, entry.value));
    print('Wrote ${entry.key}/ic_launcher.png (${entry.value}px)');
  }

  print('Done. Android launcher icons (light + dark) generated under $_resBase.');
  print('Ensure AndroidManifest uses android:icon="@drawable/ic_launcher".');
}

/// Resizes image to cover [size]x[size] and center-crops to square (no letterboxing).
/// Use so the launcher circle is fully filled by the image.
List<int> _resizeToSquareCover(img.Image source, int size) {
  final minDim = source.width < source.height ? source.width : source.height;
  final scale = size / minDim;
  final w = (source.width * scale).round();
  final h = (source.height * scale).round();
  final scaled = img.copyResize(
    source,
    width: w,
    height: h,
    interpolation: img.Interpolation.cubic,
  );
  final x = (scaled.width - size) ~/ 2;
  final y = (scaled.height - size) ~/ 2;
  final cropped = img.copyCrop(scaled, x: x, y: y, width: size, height: size);
  return img.encodePng(cropped);
}
