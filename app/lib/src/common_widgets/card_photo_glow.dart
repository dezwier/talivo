import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The card's glow: behind its text, a soft colour field made of the card's own
/// photo, as on the printed cards (`api/app/templates/flashcards/_card_field.html`).
///
/// The photo (assumed to fill the top of the card, as wide as it is tall at
/// most) is mirrored into the text area below it, as in still water, shrunk to
/// a few pixels so only its colours are left, grown back smooth, given a
/// little more colour, then washed with the card's surface colour (most of
/// all behind the words) so the text keeps its contrast. The photo above fades
/// into it instead of into flat white: each card glows in its own colours.
///
/// Fills its parent; fades in once painted. Paints nothing until then, or
/// when [bytes] is null.
class CardPhotoGlow extends StatefulWidget {
  const CardPhotoGlow({
    super.key,
    required this.bytes,
    required this.cacheKey,
  });

  /// The photo, encoded (JPEG, WebP, ...).
  final Uint8List? bytes;

  /// Names the photo in the glow cache (e.g. its URL).
  final String cacheKey;

  /// Fraction of the photo's height that fades into the glow.
  static const double photoFadePortion = 0.2;

  /// A mask for a picture (with [BlendMode.dstIn]): opaque down to its last [portion], then out
  /// along a smoothstep, as the printed cards bake it. The vocab card's photo fades with it, and a
  /// theory card's art.
  static Shader photoFade(Rect bounds, {double portion = photoFadePortion}) {
    const steps = 8;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.black,
        for (var i = 0; i <= steps; i++) Colors.black.withValues(alpha: 1 - _smooth(i / steps)),
      ],
      stops: [
        0,
        for (var i = 0; i <= steps; i++) 1 - portion + portion * i / steps,
      ],
    ).createShader(bounds);
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);

  @override
  State<CardPhotoGlow> createState() => _CardPhotoGlowState();
}

class _CardPhotoGlowState extends State<CardPhotoGlow> {
  ui.Image? _field;
  String? _fieldKey;

  void _request(String key, Uint8List bytes, double aspect, Color wash) {
    if (_fieldKey == key) return;
    _fieldKey = key;
    final cached = CardPhotoGlowPainter.cached(key);
    if (cached != null) {
      _field = cached;
      return;
    }
    _field = null;
    CardPhotoGlowPainter.paint(key, bytes, aspect: aspect, wash: wash).then(
      (image) {
        if (!mounted || _fieldKey != key) return;
        setState(() => _field = image);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes;
    if (bytes == null || bytes.isEmpty) return const SizedBox.expand();
    final wash = Theme.of(context).colorScheme.surface;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth, h = constraints.maxHeight;
        if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
          return const SizedBox.shrink();
        }
        // The card's shape in steps of 0.1: a card that grows a little keeps its glow.
        final aspect = (h / w * 10).round() / 10;
        _request(
          '${widget.cacheKey}|$aspect|${wash.toARGB32()}',
          bytes,
          aspect,
          wash,
        );
        final field = _field;
        return AnimatedOpacity(
          opacity: field == null ? 0 : 1,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          child: field == null
              ? const SizedBox.expand()
              : RawImage(
                  image: field,
                  width: w,
                  height: h,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
        );
      },
    );
  }
}

/// Paints and caches the glow fields of [CardPhotoGlow].
class CardPhotoGlowPainter {
  CardPhotoGlowPainter._();

  /// The field's width in pixels; it is smooth, so it is drawn scaled up.
  static const int fieldWidth = 96;

  /// The width the colours are shrunk to before they are grown back.
  static const int tinyWidth = 7;
  static const double saturate = 1.35;
  static const double brighten = 1.08;

  /// The surface colour over the whole field, and again behind the text.
  static const double wash = 0.8;
  static const double washText = 0.35;

  static const int _maxCached = 48;
  static final LinkedHashMap<String, ui.Image> _cache =
      LinkedHashMap<String, ui.Image>();
  static final Map<String, Future<ui.Image?>> _pending = {};

  static ui.Image? cached(String key) {
    final hit = _cache.remove(key);
    if (hit != null) _cache[key] = hit;
    return hit;
  }

  static Future<ui.Image?> paint(
    String key,
    Uint8List bytes, {
    required double aspect,
    required Color wash,
  }) {
    final hit = cached(key);
    if (hit != null) return Future.value(hit);
    return _pending[key] ??= _paint(bytes, aspect, wash).then((image) {
      _pending.remove(key);
      if (image != null) {
        _cache[key] = image;
        while (_cache.length > _maxCached) {
          _cache.remove(_cache.keys.first);
        }
      }
      return image;
    }, onError: (Object _) {
      _pending.remove(key);
      return null;
    });
  }

  static Future<ui.Image?> _paint(
    Uint8List bytes,
    double aspect,
    Color washColor,
  ) async {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
    final photo = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final fw = fieldWidth, fh = math.max(2, (fieldWidth * aspect).round());

      // 1) The photo across the top, its reflections tiled down the card.
      final photoH = math.min(fw.toDouble(), fh * 0.75);
      final tiled = await _record(fw, fh, (canvas) {
        for (var k = 0; k * photoH < fh; k++) {
          _drawCover(
            canvas,
            photo,
            Rect.fromLTWH(0, k * photoH, fw.toDouble(), photoH),
            mirrored: k.isOdd,
          );
        }
      });

      // 2) Only its colours: a few pixels...
      final th = math.max(2, (tinyWidth * aspect).round());
      final tiny = await _record(tinyWidth, th, (canvas) {
        canvas.drawImageRect(
          tiled,
          _bounds(tiled),
          Rect.fromLTWH(0, 0, tinyWidth.toDouble(), th.toDouble()),
          Paint()..filterQuality = FilterQuality.medium,
        );
      });
      tiled.dispose();

      // 3) ...grown back smooth, with more colour, then washed.
      final field = await _record(fw, fh, (canvas) {
        final blur = fw * 0.06, pad = blur * 3;
        canvas.saveLayer(
          null,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        );
        canvas.drawImageRect(
          tiny,
          _bounds(tiny),
          Rect.fromLTWH(-pad, -pad, fw + 2 * pad, fh + 2 * pad),
          Paint()
            ..filterQuality = FilterQuality.high
            ..colorFilter =
                ColorFilter.matrix(_saturateMatrix(saturate, brighten)),
        );
        canvas.restore();

        final all = Rect.fromLTWH(0, 0, fw.toDouble(), fh.toDouble());
        canvas.drawRect(
          all,
          Paint()..color = washColor.withValues(alpha: wash),
        );
        // Lighter still behind the words: the text fills the card below the photo.
        final textTop = photoH, textH = fh - photoH;
        final centre = Offset(fw / 2, textTop + textH / 2);
        final radius = math.sqrt(fw * fw + textH * textH) * 0.62;
        canvas.drawRect(
          all,
          Paint()
            ..shader = ui.Gradient.radial(
              centre,
              radius,
              [
                for (var i = 0; i <= 8; i++)
                  washColor.withValues(alpha: washText * (1 - _smooth(i / 8))),
              ],
              [for (var i = 0; i <= 8; i++) i / 8],
            ),
        );
      });
      tiny.dispose();
      return field;
    } finally {
      photo.dispose();
    }
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);

  static Rect _bounds(ui.Image image) =>
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  /// [image] as `BoxFit.cover` draws it into [rect], upside down if [mirrored].
  static void _drawCover(
    Canvas canvas,
    ui.Image image,
    Rect rect, {
    required bool mirrored,
  }) {
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final scale = math.max(rect.width / iw, rect.height / ih);
    final sw = rect.width / scale, sh = rect.height / scale;
    final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
    canvas.save();
    canvas.clipRect(rect);
    if (mirrored) {
      canvas.translate(0, rect.center.dy * 2);
      canvas.scale(1, -1);
    }
    canvas.drawImageRect(
      image,
      src,
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  static Future<ui.Image> _record(
    int width,
    int height,
    void Function(Canvas canvas) draw,
  ) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    final picture = recorder.endRecording();
    return picture.toImage(width, height).whenComplete(picture.dispose);
  }

  /// CSS `saturate(s) brightness(b)` as a colour matrix.
  static List<double> _saturateMatrix(double s, double b) {
    const r = 0.2126, g = 0.7152, bl = 0.0722;
    final m = <double>[
      r + (1 - r) * s,
      g - g * s,
      bl - bl * s,
      0,
      0,
      r - r * s,
      g + (1 - g) * s,
      bl - bl * s,
      0,
      0,
      r - r * s,
      g - g * s,
      bl + (1 - bl) * s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        m[row * 5 + col] *= b;
      }
    }
    return m;
  }
}
