import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

/// Plays a clip by its absolute URL; replaced in tests.
typedef ExampleClipPlayer = Future<void> Function(String url);

/// The sound of a theory card's examples: `POST /course/cards/{id}/examples/{index}/audio` gives
/// the clip's URL (the server makes it on first ask, from the card's stored text only), which is
/// kept in memory per card and example and played on the vocab cards' player.
class ExampleAudioService {
  ExampleAudioService({CourseTransport transport = const ApiClientCourseTransport(), ExampleClipPlayer? player})
      : _transport = transport,
        _player = player ?? LemmaAudioService.playUrl;

  /// The one the back of a theory card uses (its URLs outlive the card); swapped in tests.
  static ExampleAudioService instance = ExampleAudioService();

  final CourseTransport _transport;
  final ExampleClipPlayer _player;
  final _urls = <(int, int), String>{};
  final _asking = <(int, int), Future<String>>{};

  /// The clip's URL as the API gives it; asked once per card and example while it succeeds.
  Future<String> url({required int cardId, required int index}) {
    final key = (cardId, index);
    final known = _urls[key];
    if (known != null) return Future.value(known);
    final asking = _asking[key];
    if (asking != null) return asking;
    return _asking[key] = _ask(key);
  }

  Future<String> _ask((int, int) key) async {
    final (cardId, index) = key;
    try {
      await Future<void>.value(); // in _asking before the first await can finish
      final data = await _transport.post('/course/cards/$cardId/examples/$index/audio');
      final url = data is Map ? data['url'] : null;
      if (url is! String || url.isEmpty) throw const FormatException('example audio without a url');
      return _urls[key] = url;
    } finally {
      _asking.remove(key);
    }
  }

  /// Ask for the clip (when not known yet) and play it to its end.
  Future<void> play({required int cardId, required int index}) async {
    final clip = await url(cardId: cardId, index: index);
    await _player(ApiConfig.absoluteUrl(clip));
  }
}
