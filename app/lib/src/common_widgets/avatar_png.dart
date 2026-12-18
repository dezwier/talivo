import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:lfd_account/lfd_account.dart' show AvatarPainter, Avatars;

/// The avatars already drawn, by id and size.
final Map<String, Future<Uint8List>> _drawn = {};

/// The avatar [id] (or [seed]'s fallback, as LfdAvatar shows it) as a round PNG [pixels]
/// across: for Apple's tab bar, which takes images, not widgets. Drawn once per avatar and size.
Future<Uint8List> avatarPng(String? id, {required Object seed, required int pixels}) {
  final resolved = Avatars.resolve(id, seed: seed);
  final key = '$resolved@$pixels';
  return _drawn[key] ??= _draw(resolved, pixels)
    ..catchError((Object _) {
      _drawn.remove(key);
      return Uint8List(0);
    });
}

Future<Uint8List> _draw(String id, int pixels) async {
  final size = pixels.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.clipPath(ui.Path()..addOval(ui.Rect.fromLTWH(0, 0, size, size)));
  AvatarPainter(Avatars.ids.indexOf(id)).paint(canvas, ui.Size(size, size));
  final image = await recorder.endRecording().toImage(pixels, pixels);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
