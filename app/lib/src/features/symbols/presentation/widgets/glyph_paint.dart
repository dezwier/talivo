import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/symbols/domain/trace_check.dart';

/// How much of the pad's side a symbol takes at most.
const _glyphShare = 0.66;

/// Paints [symbol] in the middle of a square pad [padSize] a side, as large as fits: the faint
/// symbol to trace, the answer shown after a drawing, and the mask a tracing is checked against
/// all use this, so what is checked is exactly what was shown.
void paintGlyph(Canvas canvas, String symbol, {required double padSize, required TextStyle style}) {
  if (padSize <= 0 || symbol.isEmpty) return;
  final painter = TextPainter(
    text: TextSpan(text: symbol, style: style.copyWith(fontSize: padSize * _glyphShare, height: 1.0)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final room = padSize * (_glyphShare + 0.16);
  final scale = painter.width > room ? room / painter.width : 1.0;
  canvas.save();
  canvas.translate(padSize / 2, padSize / 2);
  canvas.scale(scale);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
  painter.dispose();
}

/// [symbol] as [paintGlyph] paints it on a pad of [padSize], as a mask of [size] cells a side.
Future<GlyphMask> renderGlyphMask(String symbol, {required double padSize, required TextStyle style, int size = 64}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(size / padSize);
  paintGlyph(canvas, symbol, padSize: padSize, style: style.copyWith(color: const Color(0xFF000000)));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  final cells = Uint8List(size * size);
  if (data != null) {
    for (var i = 0; i < size * size; i++) {
      if (data.getUint8(i * 4 + 3) > 48) cells[i] = 1;
    }
  }
  return GlyphMask(size, cells);
}
