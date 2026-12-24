import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';

/// Claims the player, then plays the absolute URL [resolveUrl] gives (unless it was stopped
/// meanwhile): [LemmaAudioService.playResolved]; replaced in tests.
typedef SymbolClipPlayer = Future<void> Function(Future<String> Function() resolveUrl);

/// The sound of a symbol: the clip's URL is asked once per language and symbol, kept in memory,
/// and played on the vocab cards' player. A silent symbol plays nothing.
class SymbolAudioService {
  SymbolAudioService({SymbolsService service = const SymbolsService(), SymbolClipPlayer? player})
      : _service = service,
        _player = player ?? LemmaAudioService.playResolved;

  /// The one the lesson and the cards use; swapped in tests.
  static SymbolAudioService instance = SymbolAudioService();

  final SymbolsService _service;
  final SymbolClipPlayer _player;
  final _urls = <(String, String), String>{};
  final _asking = <(String, String), Future<String>>{};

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
      await _player(() async => ApiConfig.absoluteUrl(await _url(learningLanguage, card.key)));
    } catch (_) {
      // No clip (offline, a language without a voice): the symbol is shown without its sound.
    }
  }
}
