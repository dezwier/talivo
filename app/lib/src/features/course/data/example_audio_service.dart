import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';

/// Claims the player, then plays the clip kept as [keepAs]; without one, the absolute URL
/// [resolveUrl] gives (unless it was stopped meanwhile), which it keeps:
/// [LemmaAudioService.playResolved]; replaced in tests.
typedef ExampleClipPlayer = Future<void> Function(Future<String> Function() resolveUrl, {String? keepAs});

/// The sound of a theory card's examples: `POST /course/cards/{id}/examples/{index}/audio` gives
/// the clip's URL (the server makes it on first ask, from the card's stored text only), which is
/// kept in memory per card, example and its text (a card made again in place asks again) and played
/// on the vocab cards' player. A clip played once is kept on the device and then plays with no request.
class ExampleAudioService {
  ExampleAudioService({CourseTransport transport = const ApiClientCourseTransport(), ExampleClipPlayer? player})
      : _transport = transport,
        _player = player ?? _playKeptFirst;

  /// The one the back of a theory card uses (its URLs outlive the card); swapped in tests.
  static ExampleAudioService instance = ExampleAudioService();

  final CourseTransport _transport;
  final ExampleClipPlayer _player;
  final _urls = <(int, int, String), String>{};
  final _asking = <(int, int, String), Future<String>>{};

  static Future<void> _playKeptFirst(Future<String> Function() resolveUrl, {String? keepAs}) =>
      LemmaAudioService.playResolved(resolveUrl, keepAs: keepAs, keptFirst: true);

  /// The clip's URL as the API gives it; asked once per card, example and [text] while it succeeds.
  Future<String> url({required int cardId, required int index, String text = ''}) {
    final key = (cardId, index, text);
    final known = _urls[key];
    if (known != null) return Future.value(known);
    final asking = _asking[key];
    if (asking != null) return asking;
    return _asking[key] = _ask(key);
  }

  Future<String> _ask((int, int, String) key) async {
    final (cardId, index, _) = key;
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

  /// Claim the player at once, ask for the clip (when not known yet) and play it to its end; a
  /// stop meanwhile (the learner moved on) leaves it unplayed.
  Future<void> play({required int cardId, required int index, String text = ''}) =>
      _player(
        () async => ApiConfig.absoluteUrl(await url(cardId: cardId, index: index, text: text)),
        keepAs: ClipStore.nameOf('example', '$cardId|$index|$text'),
      );
}
