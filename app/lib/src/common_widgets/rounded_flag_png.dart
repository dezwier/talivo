import 'dart:typed_data';
import 'dart:ui' as ui;

/// The flags already made, by [roundedFlagPng]'s cacheKey.
final Map<String, Future<Uint8List>> _made = {};

/// [png] (a flag) as a PNG with rounded corners, at its own size: the corner radius is
/// [radiusFraction] of its width, as LanguageFlagWidget rounds flags. For Apple's tab bar,
/// which draws an image as it is given. With [cacheKey], a flag is made once.
Future<Uint8List> roundedFlagPng(
  Uint8List png, {
  double radiusFraction = 0.12,
  String? cacheKey,
}) {
  if (cacheKey == null) return _round(png, radiusFraction);
  return _made[cacheKey] ??= _round(png, radiusFraction)
    ..catchError((Object _) {
      _made.remove(cacheKey);
      return Uint8List(0);
    });
}

Future<Uint8List> _round(Uint8List png, double radiusFraction) async {
  final codec = await ui.instantiateImageCodec(png);
  final source = (await codec.getNextFrame()).image;
  final width = source.width.toDouble();
  final height = source.height.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final bounds = ui.Rect.fromLTWH(0, 0, width, height);
  canvas.clipRRect(ui.RRect.fromRectAndRadius(
      bounds, ui.Radius.circular(width * radiusFraction)));
  canvas.drawImage(source, ui.Offset.zero,
      ui.Paint()..filterQuality = ui.FilterQuality.high);
  final rounded =
      await recorder.endRecording().toImage(source.width, source.height);
  final bytes = await rounded.toByteData(format: ui.ImageByteFormat.png);
  source.dispose();
  rounded.dispose();
  return bytes!.buffer.asUint8List();
}
