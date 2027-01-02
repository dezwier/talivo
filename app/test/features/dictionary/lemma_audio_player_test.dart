import 'dart:async';
import 'dart:io';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

/// The device's players, as the app's clip player sees them. A player answers every call unless
/// the test makes it deaf to one, like an iOS player that waits on a clip that never loads.
class FakePlayers extends AudioplayersPlatformInterface {
  final _events = <String, StreamController<AudioEvent>>{};

  /// Every player made, in order.
  final made = <String>[];

  /// What each started clip was: the player, the path or link, and whether it is a file on the device.
  final started = <({String player, String url, bool isLocal, List<int> bytes})>[];
  final _loaded = <String, ({String url, bool isLocal, List<int> bytes})>{};

  /// Players that load no clip any more: the call is not answered.
  final deafToClips = <String>{};

  /// Players whose `stop` is not answered.
  final deafToStop = <String>{};

  String get current => made.last;

  Future<void> _answer(String playerId, [Set<String> deaf = const {}]) =>
      deaf.contains(playerId) ? Completer<void>().future : Future.value();

  /// The clip on [playerId] played to its end.
  void end(String playerId) => _events[playerId]!.add(const AudioEvent(eventType: AudioEventType.complete));

  @override
  Future<void> create(String playerId) async {
    made.add(playerId);
    _events[playerId] = StreamController<AudioEvent>.broadcast();
  }

  @override
  Stream<AudioEvent> getEventStream(String playerId) => _events[playerId]!.stream;

  @override
  Future<void> setSourceUrl(String playerId, String url, {bool? isLocal, String? mimeType}) async {
    await _answer(playerId, deafToClips);
    final local = isLocal ?? false;
    _loaded[playerId] = (url: url, isLocal: local, bytes: local ? File(url).readAsBytesSync() : const <int>[]);
    _events[playerId]!.add(const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true));
  }

  @override
  Future<void> setSourceBytes(String playerId, Uint8List bytes, {String? mimeType}) async {
    await _answer(playerId, deafToClips);
    _loaded[playerId] = (url: '', isLocal: false, bytes: bytes);
    _events[playerId]!.add(const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true));
  }

  @override
  Future<void> resume(String playerId) async {
    await _answer(playerId);
    final clip = _loaded[playerId]!;
    started.add((player: playerId, url: clip.url, isLocal: clip.isLocal, bytes: clip.bytes));
  }

  @override
  Future<void> stop(String playerId) => _answer(playerId, deafToStop);

  @override
  Future<void> dispose(String playerId) => _answer(playerId);
  @override
  Future<void> pause(String playerId) => _answer(playerId);
  @override
  Future<void> release(String playerId) => _answer(playerId);
  @override
  Future<void> seek(String playerId, Duration position) => _answer(playerId);
  @override
  Future<void> setBalance(String playerId, double balance) => _answer(playerId);
  @override
  Future<void> setVolume(String playerId, double volume) => _answer(playerId);
  @override
  Future<void> setReleaseMode(String playerId, ReleaseMode releaseMode) => _answer(playerId);
  @override
  Future<void> setPlaybackRate(String playerId, double playbackRate) => _answer(playerId);
  @override
  Future<void> setAudioContext(String playerId, AudioContext audioContext) => _answer(playerId);
  @override
  Future<void> setPlayerMode(String playerId, PlayerMode playerMode) => _answer(playerId);
  @override
  Future<int?> getDuration(String playerId) async => 1000;
  @override
  Future<int?> getCurrentPosition(String playerId) async => 0;
  @override
  Future<void> emitLog(String playerId, String message) async {}
  @override
  Future<void> emitError(String playerId, String code, String message) async {}
}

class FakeGlobalPlayers implements GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}
  @override
  Future<void> setGlobalAudioContext(AudioContext ctx) async {}
  @override
  Future<void> emitGlobalLog(String message) async {}
  @override
  Future<void> emitGlobalError(String code, String message) async {}
  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();
}

late Future<http.Response> Function(http.Request request) answer;
final requests = <http.Request>[];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Before the app's player is made: it keeps the platform it was made with.
  final players = FakePlayers();
  AudioplayersPlatformInterface.instance = players;
  GlobalAudioplayersPlatformInterface.instance = FakeGlobalPlayers();
  http.runWithClient(
    ApiClient.new,
    () => MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
  );
  // The time a player gets to answer, and a wait that is longer than two of them.
  LemmaAudioService.playStartTimeout = const Duration(milliseconds: 150);
  LemmaAudioService.stopTimeout = const Duration(milliseconds: 100);
  Future<void> afterTheTimeLimits() => Future<void>.delayed(const Duration(milliseconds: 500));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    players.started.clear();
    answer = (request) async => fail('no request expected: ${request.url}');
  });

  String link(int id) => 'https://media.talivo.org/assets/audio/$id/a.mp3?v=1';

  /// The app's client answers the link of lemma [id] with [bytes], and no other.
  void serve(int id, List<int> bytes) => answer = (request) async => '${request.url}' == link(id)
      ? http.Response.bytes(bytes, 200, headers: {'content-type': 'audio/mpeg'})
      : http.Response('not the clip of $id', 404);

  /// Starts the clip of lemma [id]; the answer says how its play stands.
  ({bool done, Object? error}) Function() play(int id) {
    var done = false;
    Object? error;
    unawaited(LemmaAudioService.playLemma(lemmaId: id, audioPath: link(id)).then<void>(
      (_) => done = true,
      onError: (Object e) {
        done = true;
        error = e;
      },
    ));
    return () => (done: done, error: error);
  }

  /// The clip that plays runs to its end.
  Future<void> endClip() async {
    players.end(players.started.last.player);
    await pumpEventQueue();
  }

  test('a clip is downloaded by the app and handed to the player as an .mp3 file, never as a link', () async {
    serve(61, [1, 2, 3]);
    final state = play(61);
    await pumpEventQueue();

    final clip = players.started.single;
    expect(clip.isLocal, isTrue);
    expect(clip.url, endsWith('.mp3'));
    expect(clip.bytes, [1, 2, 3]);
    expect('${requests.single.url}', link(61));
    expect(state().done, isFalse);

    await endClip();
    expect(state(), (done: true, error: null));
  });

  test('the same clip played again is another file: a player does not load a path twice', () async {
    serve(62, [4]);
    play(62);
    await pumpEventQueue();
    play(62);
    await pumpEventQueue();

    expect(players.started.map((clip) => clip.bytes), [
      [4],
      [4],
    ]);
    expect(players.started.first.url, isNot(players.started.last.url));
    await endClip();
  });

  test('a player that does not load a clip is replaced, and the clip plays on the other', () async {
    serve(63, [5]);
    final stuck = players.current;
    players.deafToClips.add(stuck);
    final state = play(63);
    await afterTheTimeLimits();

    expect(players.current, isNot(stuck));
    expect(players.started.single.player, players.current);
    expect(players.started.single.bytes, [5]);
    await endClip();
    expect(state(), (done: true, error: null));

    // And the clips after it play at once.
    serve(64, [6]);
    play(64);
    await pumpEventQueue();
    expect(players.started.last.bytes, [6]);
    await endClip();
  });

  test('a stop that is not answered does not hold up the next clip', () async {
    serve(65, [7]);
    play(65);
    await pumpEventQueue();
    final first = players.current;
    expect(players.started.single.bytes, [7]);
    await endClip();

    players.deafToStop.add(first);
    serve(66, [8]);
    final state = play(66);
    await afterTheTimeLimits();

    expect(players.current, isNot(first));
    expect(players.started.last.bytes, [8]);
    expect(players.started.last.player, players.current);
    await endClip();
    expect(state(), (done: true, error: null));
  });

  test('a stop() that is not answered does not hold up the next clip either', () async {
    serve(67, [9]);
    play(67);
    await pumpEventQueue();
    final first = players.current;
    players.deafToStop.add(first);

    unawaited(LemmaAudioService.stop());
    serve(68, [10]);
    play(68);
    await afterTheTimeLimits();

    expect(players.started.last.bytes, [10]);
    expect(players.started.last.player, isNot(first));
    await endClip();
  });
}
