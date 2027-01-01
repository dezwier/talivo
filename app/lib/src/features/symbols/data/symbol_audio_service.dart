import 'dart:typed_data';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// Claims the player, then plays the clip kept as [keepAs]; without one, the absolute URL
/// [resolveUrl] gives (unless it was stopped meanwhile), which it keeps:
/// [LemmaAudioService.playResolved]; replaced in tests.
typedef SymbolClipPlayer = Future<void> Function(Future<String> Function() resolveUrl, {String? keepAs});

/// The sound of a symbol: the clip's URL is asked once per language and symbol, kept in memory,
/// and played on the vocab cards' player. A silent symbol plays nothing. The clips are kept on the
/// device ([ClipStore]), once played or fetched ahead ([keepAhead]), and then play with no request.
class SymbolAudioService {
  SymbolAudioService({
    SymbolsService service = const SymbolsService(),
    SymbolClipPlayer? player,
    Future<Uint8List> Function(String url)? download,
  })  : _service = service,
        _player = player ?? _playKeptFirst,
        _download = download ?? _fromApiClient;

  /// The one the lesson and the cards use; swapped in tests.
  static SymbolAudioService instance = SymbolAudioService();

  /// So many clips failing in a row end [keepAhead]: no connection, or a language without a voice.
  static const _maxFailuresInARow = 3;

  final SymbolsService _service;
  final SymbolClipPlayer _player;
  final Future<Uint8List> Function(String url) _download;
  final _urls = <(String, String), String>{};
  final _asking = <(String, String), Future<String>>{};

  /// The last [keepAhead], and its number.
  Future<void> _ahead = Future.value();
  int _aheadRun = 0;

  static Future<Uint8List> _fromApiClient(String url) async =>
      Uint8List.fromList(await ApiClient().getBytesFromUrl(url, skipAuth: true));

  static Future<void> _playKeptFirst(Future<String> Function() resolveUrl, {String? keepAs}) =>
      LemmaAudioService.playResolved(resolveUrl, keepAs: keepAs, keptFirst: true);

  static String _clipName(String language, String key) => ClipStore.nameOf('symbol', '$language|$key');

  Future<String> _url(String language, String key) {
    final id = (language, key);
    final known = _urls[id];
    if (known != null) return Future.value(known);
    return _asking[id] ??= () async {
      try {
        await Future<void>.value(); // in _asking before the first await can finish
        return _urls[id] = await _service.audioUrl(learningLanguage: language, key: key);
      } finally {
        _asking.remove(id);
      }
    }();
  }

  /// Says [card] of [learningLanguage]; a stop meanwhile (the learner moved on) leaves it unplayed.
  /// Never throws: a symbol without sound stays silent.
  Future<void> play(SymbolCard card, {required String learningLanguage}) async {
    if (card.silent || learningLanguage.isEmpty) return;
    try {
      await _player(
        () async => ApiConfig.absoluteUrl(await _url(learningLanguage, card.key)),
        keepAs: _clipName(learningLanguage, card.key),
      );
    } catch (_) {
      // No clip (offline and never kept, a language without a voice): the symbol is shown without
      // its sound.
    }
  }

  /// Downloads the clips the next lessons need ([symbolsToHearNext]) that are not kept yet, one after
  /// another. A clip that fails is skipped, [_maxFailuresInARow] end it. It also ends once it is no
  /// longer [wanted] (another user or pair), or when a newer call takes over. Never throws.
  Future<void> keepAhead(
    SymbolLessonCounts counts, {
    required String learningLanguage,
    bool Function()? wanted,
  }) {
    final run = ++_aheadRun;
    final before = _ahead;
    return _ahead = () async {
      await before; // its last clip may be one of these
      var failures = 0;
      for (final card in symbolsToHearNext(counts)) {
        if (run != _aheadRun || wanted?.call() == false) return;
        final name = _clipName(learningLanguage, card.key);
        if (await ClipStore.has(name)) continue;
        try {
          final url = ApiConfig.absoluteUrl(await _url(learningLanguage, card.key));
          await ClipStore.write(name, await _download(url), url: url);
          failures = 0;
        } catch (_) {
          if (++failures == _maxFailuresInARow) return;
        }
      }
    }();
  }
}
