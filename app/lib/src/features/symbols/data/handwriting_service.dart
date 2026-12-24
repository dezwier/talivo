import 'package:flutter/foundation.dart';
import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart';

import 'package:archipelago/src/features/symbols/domain/ink.dart';

/// Reads handwriting: what a drawing of a symbol looks like. Replaced in tests.
abstract class HandwritingReader {
  /// Gets the reader of [language] ready (its model is downloaded once per device); false when
  /// it cannot read that language here.
  Future<bool> prepare(String language);

  /// What [strokes], drawn on a pad [padSize] wide and high, read as: the best guesses first.
  /// Waits a while for a reader that is still getting ready. Null when nothing can be read (no
  /// reader for the language, its model did not arrive, an error).
  Future<List<String>?> read(String language, List<InkStroke> strokes, {required double padSize});
}

/// Google ML Kit's on-device handwriting reader (iOS and Android): the drawing never leaves the
/// phone. A language's model (about 20 MB) is downloaded the first time it is needed. Nothing
/// here throws: without a reader the lesson asks the learner to judge the drawing.
class MlKitHandwritingReader implements HandwritingReader {
  MlKitHandwritingReader();

  /// The app's reader; replaced in tests.
  static HandwritingReader instance = MlKitHandwritingReader();

  /// Talivo's language codes to ML Kit's model tags (BCP 47).
  static const modelTags = <String, String>{
    'jp': 'ja',
    'th': 'th',
    'hi': 'hi',
    'ru': 'ru',
    'uk': 'uk',
    'bg': 'bg',
    'sr': 'sr-Cyrl',
    'el': 'el',
    'ko': 'ko',
    'ar': 'ar',
    'he': 'he',
    'ka': 'ka',
    'hy': 'hy',
    'bn': 'bn',
    'ta': 'ta',
  };

  /// How long a check waits for the model before the learner judges the drawing themselves.
  static const modelWait = Duration(seconds: 25);

  final _models = DigitalInkRecognizerModelManager();
  final _recognizers = <String, DigitalInkRecognizer>{};
  final _ready = <String>{};
  final _preparing = <String, Future<bool>>{};

  static bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  static String? _tag(String language) => _supported ? modelTags[language.trim().toLowerCase()] : null;

  @override
  Future<bool> prepare(String language) {
    final tag = _tag(language);
    if (tag == null) return Future.value(false);
    if (_ready.contains(tag)) return Future.value(true);
    return _preparing[tag] ??= () async {
      try {
        final has = await _models.isModelDownloaded(tag) || await _models.downloadModel(tag, isWifiRequired: false);
        if (has) _ready.add(tag);
        return has;
      } catch (_) {
        return false;
      } finally {
        _preparing.remove(tag);
      }
    }();
  }

  @override
  Future<List<String>?> read(String language, List<InkStroke> strokes, {required double padSize}) async {
    final tag = _tag(language);
    if (tag == null || strokes.isEmpty) return null;
    // The model may still be on its way (the first lesson on this phone): the check waits for it.
    if (!_ready.contains(tag) && !await prepare(language).timeout(modelWait, onTimeout: () => false)) return null;
    try {
      final ink = Ink()
        ..strokes = [
          for (final stroke in strokes)
            Stroke()..points = [for (final p in stroke.points) StrokePoint(x: p.x, y: p.y, t: p.t)],
        ];
      final recognizer = _recognizers[tag] ??= DigitalInkRecognizer(languageCode: tag);
      final candidates = await recognizer.recognize(
        ink,
        context: DigitalInkRecognitionContext(writingArea: WritingArea(width: padSize, height: padSize)),
      );
      return [for (final candidate in candidates) candidate.text];
    } catch (_) {
      return null;
    }
  }
}
