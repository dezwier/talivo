// ignore_for_file: avoid_print
//
// Generates a square launcher asset by center-cropping the logo to fill the square
// (zoom-in / cover). Use this so the Android launcher circle is fully filled by
// the image with no white background.
//
// Run from app directory: dart run tool/generate_launcher_square.dart
// Then run: dart run flutter_launcher_icons
//
// pubspec.yaml flutter_launcher_icons.image_path should point to the output:
// assets/images/app_logo_launcher_square.png

import 'dart:io';

import 'package:image/image.dart' as img;

const String _sourcePath = 'assets/images/app_logo_dark.jpeg';
const String _outPath = 'assets/images/app_logo_launcher_square.png';
const int _size = 1024;

void main() async {
  final file = File(_sourcePath);
  if (!file.existsSync()) {
    print('Error: $_sourcePath not found. Run from app directory.');
    exit(1);
  }

  final bytes = await file.readAsBytes();
  final image = img.decodeImage(bytes);
  if (image == null) {
    print('Error: Could not decode $_sourcePath');
    exit(1);
  }

  final square = _centerCropToSquare(image, _size);
  final outFile = File(_outPath);
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(img.encodePng(square));
  print('Wrote $_outPath (${_size}x$_size, center-cropped cover).');
  print('Run: dart run flutter_launcher_icons');
}

/// Scale image to cover [size]x[size] and center-crop to square (no letterboxing).
img.Image _centerCropToSquare(img.Image source, int size) {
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
  return img.copyCrop(scaled, x: x, y: y, width: size, height: size);
}
