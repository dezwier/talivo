import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart' show BytesSource;
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// `POST /symbols/audio`: the symbol `x` has the clip `/x.mp3`.
class _Api implements CourseTransport {
  final asked = <String>[];
  bool offline = false;

  /// A network that hangs: no ask is ever answered.
  bool hangs = false;

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    final key = (body! as Map)['key'] as String;
    asked.add(key);
    if (offline) throw NetworkException('offline');
    if (hangs) await Completer<void>().future;
    return {'url': '/$key.mp3'};
  }

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

SymbolCard _card(String key, {bool silent = false, bool inDeck = false, bool due = false}) =>
    SymbolCard(key: key, symbol: key, romanization: key, silent: silent, inDeck: inDeck, due: due);

/// What the lessons offer with [fresh] new symbols (`n0`, `n1`, ...), [due] due ones (`d0`, ...) and
/// [practice] to practise (`p0`, ...).
SymbolLessonCounts _counts({int fresh = 0, int due = 0, int practice = 0}) =>
    SymbolLessonCounts.of(SymbolBoard(learningLanguage: 'ja', decks: [
      SymbolDeck(key: 'h', name: 'H', groups: [
        SymbolGroup(key: 'g', kind: 'basic', symbols: [
          for (var i = 0; i < fresh; i++) _card('n$i'),
          for (var i = 0; i < due; i++) _card('d$i', inDeck: true, due: true),
          for (var i = 0; i < practice; i++) _card('p$i', inDeck: true),
        ]),
      ]),
    ]));

void main() {
  late _Api api;
  late List<String> downloaded;
  late Future<Uint8List> Function(String url) answer;
  late SymbolAudioService audio;

  String link(String key) => ApiConfig.absoluteUrl('/$key.mp3');
  String nameOf(String key) => ClipStore.nameOf('symbol', 'ja|$key');
  Future<void> keepAhead(SymbolLessonCounts counts, {bool Function()? wanted}) =>
      audio.keepAhead(counts, learningLanguage: 'ja', wanted: wanted);

  setUp(() {
    api = _Api();
    downloaded = [];
    answer = (_) async => Uint8List.fromList([1]);
    audio = SymbolAudioService(
      service: SymbolsService(transport: api),
      download: (url) {
        downloaded.add(url);
        return answer(url);
      },
    );
  });

  test("play keeps the clip under the symbol's name", () async {
    String? kept;
    final audio = SymbolAudioService(
      service: SymbolsService(transport: api),
      player: (resolve, {keepAs}) async => kept = keepAs,
    );
    await audio.play(_card('あ'), learningLanguage: 'ja');
    expect(kept, ClipStore.nameOf('symbol', 'ja|あ'));
  });

  test('a clip kept ahead plays after a restart without a connection; one never kept stays silent', () async {
    final played = <List<int>>[];
    LemmaAudioService.debugPlaySource = (source) async => played.add((source as BytesSource).bytes);
    addTearDown(() => LemmaAudioService.debugPlaySource = null);
    await keepAhead(_counts(fresh: 1));
    api.offline = true;

    final restarted = SymbolAudioService(service: SymbolsService(transport: api));
    await restarted.play(_card('n0'), learningLanguage: 'ja');
    expect(played, [[1]]);
    await restarted.play(_card('n1'), learningLanguage: 'ja');
    expect(played, hasLength(1));
  });

  test('a kept clip plays at once on a network that hangs, and asks nothing', () async {
    final played = <List<int>>[];
    LemmaAudioService.debugPlaySource = (source) async => played.add((source as BytesSource).bytes);
    addTearDown(() => LemmaAudioService.debugPlaySource = null);
    await keepAhead(_counts(fresh: 1));
    api
      ..hangs = true
      ..asked.clear();

    final restarted = SymbolAudioService(service: SymbolsService(transport: api));
    await restarted.play(_card('n0'), learningLanguage: 'ja').timeout(const Duration(seconds: 2));
    expect(played, [[1]]);
    expect(api.asked, isEmpty);
  });

  group('keepAhead', () {
    test('downloads the clips of the next lessons once, for the link play asks', () async {
      await keepAhead(_counts(fresh: 25, due: 2, practice: 3));
      expect(downloaded, [
        for (var i = 0; i < 20; i++) link('n$i'),
        link('d0'), link('d1'), link('p0'), link('p1'), link('p2'), //
      ]);
      expect(await ClipStore.read(nameOf('d1'), url: link('d1')), [1]);

      downloaded.clear();
      api.asked.clear();
      await keepAhead(_counts(fresh: 25, due: 2, practice: 3));
      expect(downloaded, isEmpty);
      expect(api.asked, isEmpty);
    });

    test('at most 50 due symbols and 100 to practise', () async {
      await keepAhead(_counts(due: 60, practice: 110));
      expect(downloaded, hasLength(150));
      expect(downloaded, contains(link('d49')));
      expect(downloaded, isNot(contains(link('d50'))));
      expect(downloaded, isNot(contains(link('p100'))));
    });

    test('a silent symbol is skipped', () async {
      await keepAhead(SymbolLessonCounts.of(SymbolBoard(learningLanguage: 'ja', decks: [
        SymbolDeck(key: 'h', name: 'H', groups: [
          SymbolGroup(key: 'g', kind: 'basic', symbols: [_card('a', silent: true), _card('b')]),
        ]),
      ])));
      expect(api.asked, ['b']);
      expect(downloaded, [link('b')]);
    });

    test('one after another', () async {
      final first = Completer<Uint8List>();
      answer = (_) => first.future;
      final keeping = keepAhead(_counts(fresh: 3));
      await pumpEventQueue();
      expect(downloaded, hasLength(1));
      first.complete(Uint8List.fromList([1]));
      await keeping;
      expect(downloaded, hasLength(3));
    });

    test('a clip that fails is skipped, and asked again the next time', () async {
      answer = (url) async => url == link('n1') ? throw NotFoundException('gone') : Uint8List.fromList([1]);
      await keepAhead(_counts(fresh: 6));
      expect(downloaded, hasLength(6));
      expect(await ClipStore.read(nameOf('n1')), isNull);
      expect(await ClipStore.read(nameOf('n5')), [1]);

      downloaded.clear();
      await keepAhead(_counts(fresh: 6));
      expect(downloaded, [link('n1')]);
    });

    test('three failures in a row (no connection) stop the rest, without throwing', () async {
      answer = (url) async => url == link('n0') ? Uint8List.fromList([1]) : throw NetworkException('offline');
      await keepAhead(_counts(fresh: 20));
      expect(downloaded, [for (var i = 0; i < 4; i++) link('n$i')]);
    });

    test('stops once it is not wanted any more', () async {
      await keepAhead(_counts(fresh: 20), wanted: () => downloaded.length < 2);
      expect(downloaded, hasLength(2));
    });

    test('a newer board takes over from one still running: no clip is fetched twice', () async {
      final first = Completer<Uint8List>();
      answer = (url) => url == link('n0') ? first.future : Future.value(Uint8List.fromList([1]));
      final older = keepAhead(_counts(fresh: 5));
      await pumpEventQueue();
      final newer = keepAhead(_counts(fresh: 3));
      first.complete(Uint8List.fromList([1]));
      await Future.wait([older, newer]);
      expect(downloaded, [link('n0'), link('n1'), link('n2')]);
    });
  });
}
