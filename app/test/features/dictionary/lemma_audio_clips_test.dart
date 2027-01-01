import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';

import '../learn/lesson_pack_fakes.dart';

/// The app has one [ApiClient], made on first use: its requests are answered by [answer].
late Future<http.Response> Function(http.Request request) answer;
final requests = <http.Request>[];

void answerClipRequestsWith(Uint8List bytes) =>
    answer = (_) async => http.Response.bytes(bytes, 200, headers: {'content-type': 'audio/mpeg'});

void failOnAnyRequest() => answer = (request) async => fail('no request expected: ${request.url}');

void goOffline() => answer = (request) async => throw http.ClientException('offline', request.url);

/// What `playLemma` hands the player for a lemma.
Future<Source?> playAndCapture({required int lemmaId, required String audioPath, bool regenerate = false}) async {
  Source? played;
  LemmaAudioService.debugPlaySource = (source) async => played = source;
  await LemmaAudioService.playLemma(lemmaId: lemmaId, audioPath: audioPath, forceRegenerate: regenerate);
  return played;
}

String _name(int id) => ClipStore.nameOf('lemma', '$id');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  http.runWithClient(
    ApiClient.new,
    () => MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    failOnAnyRequest();
  });
  tearDown(() => LemmaAudioService.debugPlaySource = null);

  String link(int id, {String text = 'a', int v = 1}) => 'https://media.talivo.org/assets/audio/$id/$text.mp3?v=$v';

  /// Fetches the clip of lemma [id] for [audioPath] as a pack does, then forgets what is in memory,
  /// as after a restart.
  Future<void> keepClip(int id, String audioPath, int byte) async {
    answerClipRequestsWith(Uint8List.fromList([byte]));
    await LemmaAudioService.prefetchLemma(lemmaId: id, audioPath: audioPath);
    LemmaAudioService.debugForgetClips();
    requests.clear();
    failOnAnyRequest();
  }

  List<int> bytesOf(Source? played) => (played! as BytesSource).bytes;

  test('a clip on the device is played without a request', () async {
    await keepClip(42, link(42), 1);
    goOffline();
    expect(bytesOf(await playAndCapture(lemmaId: 42, audioPath: link(42))), [1]);
    expect(requests, isEmpty);
  });

  test('the host of the link does not matter', () async {
    await keepClip(43, link(43), 4);
    goOffline();
    expect(bytesOf(await playAndCapture(lemmaId: 43, audioPath: '/assets/audio/43/a.mp3?v=1')), [4]);
    expect(requests, isEmpty);
  });

  test('without a clip on the device the link is played, and its bytes are kept', () async {
    answerClipRequestsWith(Uint8List.fromList([5]));
    final played = await playAndCapture(lemmaId: 44, audioPath: link(44));
    expect(played, isA<UrlSource>());
    await pumpEventQueue();
    expect(await ClipStore.read(_name(44)), [5]);
  });

  for (final (name, changed, id) in [
    ('another text', link(47, text: 'b'), 47),
    ('the same text made again', link(48, v: 2), 48),
  ]) {
    test('a clip of another link is not played: $name', () async {
      await keepClip(id, link(id), 1);
      answerClipRequestsWith(Uint8List.fromList([2]));
      final played = await playAndCapture(lemmaId: id, audioPath: changed);
      expect((played! as UrlSource).url, changed);
      await pumpEventQueue();
      expect(await ClipStore.read(_name(id)), [2]);
      // From memory now, and only for its own link.
      expect(bytesOf(await playAndCapture(lemmaId: id, audioPath: changed)), [2]);
      answerClipRequestsWith(Uint8List.fromList([3]));
      expect(await playAndCapture(lemmaId: id, audioPath: link(id, v: 9)), isA<UrlSource>());
      await pumpEventQueue();
    });
  }

  test('a clip of another link is not played offline either', () async {
    await keepClip(49, link(49), 1);
    goOffline();
    expect(await playAndCapture(lemmaId: 49, audioPath: link(49, v: 2)), isA<UrlSource>());
    await pumpEventQueue();
    expect(await ClipStore.read(_name(49)), [1]);
  });

  test('a card without a link asks the API to make the clip first', () async {
    await keepClip(50, link(50), 1);
    answerClipRequestsWith(Uint8List.fromList([2]));
    expect(bytesOf(await playAndCapture(lemmaId: 50, audioPath: '')), [2]);
    expect(requests.single.url.path, endsWith('/lemma-audio/generate'));
    expect(await ClipStore.read(_name(50)), [2]);
  });

  test('a card without a link plays the kept clip when the API cannot be asked', () async {
    await keepClip(51, link(51), 1);
    goOffline();
    expect(bytesOf(await playAndCapture(lemmaId: 51, audioPath: '')), [1]);
    expect(requests, hasLength(1));

    // The next play asks again.
    answerClipRequestsWith(Uint8List.fromList([2]));
    expect(bytesOf(await playAndCapture(lemmaId: 51, audioPath: '')), [2]);
  });

  test('a clip made for a card without a link plays offline once the lesson has filled the link in', () async {
    await keepClip(52, '', 6);
    goOffline();
    // What a prefetch or a play hands back to the card.
    expect(bytesOf(await playAndCapture(lemmaId: 52, audioPath: LemmaAudioService.audioPathFor(52))), [6]);
  });

  test('regenerating a clip drops the stored one', () async {
    await keepClip(45, link(45), 1);
    answerClipRequestsWith(Uint8List.fromList([7]));
    await playAndCapture(lemmaId: 45, audioPath: link(45), regenerate: true);
    expect(await ClipStore.read(_name(45)), [7]);
    // Also what the card plays from now on, although its link is the old one.
    LemmaAudioService.debugForgetClips();
    goOffline();
    expect(bytesOf(await playAndCapture(lemmaId: 45, audioPath: link(45))), [7]);
  });

  test('a regeneration that fails leaves no stored clip behind', () async {
    await keepClip(46, link(46), 1);
    answer = (_) async => http.Response('{"detail": "no"}', 500, headers: {'content-type': 'application/json'});
    await expectLater(playAndCapture(lemmaId: 46, audioPath: link(46), regenerate: true), throwsA(anything));
    expect(await ClipStore.read(_name(46)), isNull);
  });

  test('what is fetched for a pack is on the device afterwards', () async {
    answerClipRequestsWith(Uint8List.fromList([9]));
    // More than the six lemmas a running lesson prefetches.
    await LearnControllerAudioHelper.keepPackAudio(packOf('new', lessons: 2, cardsEach: 4, lemmasFrom: 500));
    for (var id = 501; id <= 508; id++) {
      expect(await ClipStore.read(_name(id)), [9], reason: 'lemma $id');
    }
    expect(requests, hasLength(8));
  });

  test('a clip that cannot be fetched does not stop the others', () async {
    answer = (request) async => request.url.path.endsWith('/601.mp3')
        ? http.Response('no', 500)
        : http.Response.bytes([9], 200);
    await LearnControllerAudioHelper.keepPackAudio(packOf('new', cardsEach: 2, lemmasFrom: 600));
    expect(await ClipStore.read(_name(601)), isNull);
    expect(await ClipStore.read(_name(602)), [9]);
  });

  group('a clip of no lemma', () {
    final bytesA = Uint8List.fromList([11]);
    final bytesB = Uint8List.fromList([12]);
    late List<List<int>> playedBytes;

    setUp(() {
      playedBytes = [];
      LemmaAudioService.debugForgetClips();
      LemmaAudioService.debugPlaySource = (source) async => playedBytes.add(bytesOf(source));
    });

    Future<void> play(String url, {String? keepAs}) =>
        LemmaAudioService.playResolved(() async => url, keepAs: keepAs);

    Future<void> playUnasked(String keepAs) =>
        LemmaAudioService.playResolved(() async => throw NetworkException('off'), keepAs: keepAs);

    test('kept under its name, then played with no link asked, also after a restart', () async {
      answerClipRequestsWith(bytesA);
      await play('https://x/1.mp3?v=1', keepAs: 'symbol_1');
      LemmaAudioService.debugForgetClips();
      failOnAnyRequest();
      await LemmaAudioService.playResolved(() async => fail('no link expected'), keepAs: 'symbol_1');
      expect(playedBytes, [bytesA, bytesA]);
    });

    group('a kept clip that cannot be played', () {
      setUp(() async {
        answerClipRequestsWith(bytesA);
        await play('https://x/7.mp3', keepAs: 'symbol_7');
        playedBytes.clear();
        LemmaAudioService.debugPlaySource = (source) async {
          if (listEquals(bytesOf(source), bytesA)) throw StateError('not a sound');
          expect(LemmaAudioService.playingLemmaIdNotifier.value, LemmaAudioService.otherClipId);
          playedBytes.add(bytesOf(source));
        };
      });

      test('is downloaded again, played and kept, though its link is the same', () async {
        answerClipRequestsWith(bytesB);
        await play('https://x/7.mp3', keepAs: 'symbol_7');
        expect(playedBytes, [bytesB]);
        expect(await ClipStore.read('symbol_7'), bytesB);
      });

      test('is gone when there is no other', () async {
        await expectLater(playUnasked('symbol_7'), throwsA(isA<NetworkException>()));
        expect(await ClipStore.has('symbol_7'), isFalse);
        expect(LemmaAudioService.playingLemmaIdNotifier.value, isNull);
      });
    });

    test('without a kept clip the failure is thrown as now', () async {
      await expectLater(playUnasked('symbol_2'), throwsA(isA<NetworkException>()));
      expect(playedBytes, isEmpty);
      expect(LemmaAudioService.playingLemmaIdNotifier.value, isNull);
    });

    test('a clip in memory is kept too when a name is given', () async {
      answerClipRequestsWith(bytesA);
      await play('https://x/6.mp3');
      failOnAnyRequest();
      await play('https://x/6.mp3', keepAs: 'symbol_6');
      expect(await ClipStore.read('symbol_6', url: 'https://x/6.mp3'), bytesA);
    });
  });
}
