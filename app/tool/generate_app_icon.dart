// ignore_for_file: avoid_print
//
// Generates a high-resolution app icon with margin from the small source icon.
// Run from app directory: dart run tool/generate_app_icon.dart
//
// This fixes:
// - Pixelation: outputs 1024x1024 so flutter_launcher_icons has a sharp source
// - No margin: icon is drawn at ~70% of canvas with padding around it

import 'dart:io';

import 'package:image/image.dart' as img;

void main() async {
  const String sourcePath = 'assets/images/translate_icon.png';
  const String outputPath = 'assets/images/app_icon.png';
  const int size = 1024;
  // Margin as fraction of size (e.g. 0.15 = 15% padding on each side, icon is 70% of canvas)
  const double marginFraction = 0.15;

  final File sourceFile = File(sourcePath);
  if (!sourceFile.existsSync()) {
    print('Error: Source icon not found at $sourcePath');
    exit(1);
  }

  final bytes = await sourceFile.readAsBytes();
  final source = img.decodeImage(bytes);
  if (source == null) {
    print('Error: Could not decode $sourcePath');
    exit(1);
  }

  final margin = (size * marginFraction).round();
  final iconSize = size - 2 * margin;

  // Resize source to icon size with smooth interpolation to avoid pixelation
  final resized = img.copyResize(
    source,
    width: iconSize,
    height: iconSize,
    interpolation: img.Interpolation.cubic,
  );

  // Create canvas: match icon background (black) so margin blends
  final canvas = img.Image(width: size, height: size);
  img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 255));

  // Composite the resized icon centered (with margin)
  img.compositeImage(canvas, resized, dstX: margin, dstY: margin);

  final outFile = File(outputPath);
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(img.encodePng(canvas));

  print('Generated $outputPath (${size}x$size with ${(marginFraction * 100).round()}% margin)');
}
