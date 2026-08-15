// ignore_for_file: avoid_print
//
// Generates a square launcher asset for iOS (flutter_launcher_icons).
// Fits the full Talivo wordmark (T + alivo) on the dark launcher background.
// Android uses adaptive icons instead: dart run tool/generate_android_launcher_day_night.dart
//
// Run from app directory: dart run tool/generate_launcher_square.dart
// Then run: dart run flutter_launcher_icons
//
// pubspec.yaml flutter_launcher_icons.image_path should point to the output:
// assets/images/app_logo_launcher_square.png

import 'dart:io';

import 'package:image/image.dart' as img;

const String _sourcePath = 'assets/images/app_logo_transparant.png';
const String _outPath = 'assets/images/app_logo_launcher_square.png';
const int _size = 1024;
const double _contentScale = 0.82;
const int _bgR = 0x1B;
const int _bgG = 0x1F;
const int _bgB = 0x28;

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

  final square = _fitWordmarkOnSquare(image, _size);
  final outFile = File(_outPath);
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(img.encodePng(square));
  print('Wrote $_outPath (${_size}x$_size, wordmark contained).');
  print('Run: dart run flutter_launcher_icons');
}

img.Image _fitWordmarkOnSquare(img.Image source, int size) {
  final canvas = img.Image(width: size, height: size);
  img.fill(canvas, color: img.ColorRgba8(_bgR, _bgG, _bgB, 255));
  final target = (size * _contentScale).round();
  final scale = target / (source.width > source.height ? source.width : source.height);
  final w = (source.width * scale).round();
  final h = (source.height * scale).round();
  final scaled = img.copyResize(
    source,
    width: w,
    height: h,
    interpolation: img.Interpolation.cubic,
  );
  img.compositeImage(
    canvas,
    scaled,
    dstX: (size - scaled.width) ~/ 2,
    dstY: (size - scaled.height) ~/ 2,
  );
  return canvas;
}
