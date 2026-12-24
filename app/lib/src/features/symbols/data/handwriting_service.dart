import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

  /// Talivo's language codes to ML Kit's model tags (BCP 47): what the app knows by itself. The
  /// API's script_config is the source ([useModel] takes a board's); this serves an older API.
  static final modelTags = <String, String>{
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

  /// [language] is read with the model [tag] (a board's `handwriting_model`).
  static void useModel(String language, String? tag) {
    final code = language.trim().toLowerCase();
    if (code.isNotEmpty && tag != null && tag.isNotEmpty) modelTags[code] = tag;
  }

  /// How long a check waits for the model before the learner judges the drawing themselves.
  static const modelWait = Duration(seconds: 25);

  /// How long a model's download is waited for (about 20 MB).
  static const downloadWait = Duration(minutes: 5);

  final _models = DigitalInkRecognizerModelManager();
  static const _channel = MethodChannel('google_mlkit_digital_ink_recognizer');

  /// The plugin keeps a recognizer per id: one per model.
  final _ids = <String, String>{};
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
        final has = await _models.isModelDownloaded(tag) || await _download(tag);
        if (has) _ready.add(tag);
        return has;
      } catch (_) {
        return false;
      } finally {
        _preparing.remove(tag);
      }
    }();
  }

  /// Downloads [tag]'s model and waits until it is on the phone. The plugin's own answer cannot
  /// be waited for: on iOS it never comes (google_mlkit_commons 0.12.0 listens for the download's
  /// end on the wrong object), though the model does arrive. So the download is started and the
  /// phone is asked every second whether the model is there, for up to [downloadWait].
  Future<bool> _download(String tag) async {
    var answered = false;
    unawaited(_models.downloadModel(tag, isWifiRequired: false).then((ok) => answered = ok, onError: (_) => false));
    final deadline = DateTime.now().add(downloadWait);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (answered) return true;
      try {
        if (await _models.isModelDownloaded(tag)) return true;
      } catch (_) {}
    }
    return false;
  }

  @override
  Future<List<String>?> read(String language, List<InkStroke> strokes, {required double padSize}) async {
    final tag = _tag(language);
    if (tag == null || strokes.isEmpty) return null;
    // The model may still be on its way (the first lesson on this phone): the check waits for it.
    if (!_ready.contains(tag) && !await prepare(language).timeout(modelWait, onTimeout: () => false)) return null;
    try {
      // The plugin's own channel, not its recognize(): that one fails on iOS where a guess comes
      // without a score (0.15.0 reads the missing score, an int, as a double).
      final result = await _channel.invokeMethod<List<dynamic>>('vision#startDigitalInkRecognizer', <String, dynamic>{
        'id': _ids[tag] ??= '${DateTime.now().microsecondsSinceEpoch}-$tag',
        'model': tag,
        'ink': {
          'strokes': [
            for (final stroke in strokes)
              {
                'points': [for (final p in stroke.points) {'x': p.x, 'y': p.y, 't': p.t}],
              },
          ],
        },
        'context': {
          'preContext': null,
          'writingArea': {'width': padSize, 'height': padSize},
        },
      });
      return [
        for (final candidate in result ?? const <dynamic>[])
          if (candidate is Map && candidate['text'] is String) candidate['text'] as String,
      ];
    } catch (_) {
      return null;
    }
  }
}
