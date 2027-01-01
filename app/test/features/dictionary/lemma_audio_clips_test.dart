import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_clip_store.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart';

import '../learn/lesson_pack_fakes.dart';

/// The app has one [ApiClient], made on first use: its requests are answered by [answer].
late Future<http.Response> Function(http.Request request) answer;
final requests = <http.Request>[];

void answerClipRequestsWith(Uint8List bytes) =>
    answer = (_) async => http.Response.bytes(bytes, 200, headers: {'content-type': 'audio/mpeg'});

void failOnAnyRequest() => answer = (request) async => fail('no request expected: ${request.url}');

/// What `playLemma` hands the player for a lemma.
Future<Source?> playAndCapture({required int lemmaId, required String audioPath, bool regenerate = false}) async {
  Source? played;
  LemmaAudioService.debugPlaySource = (source) async => played = source;
  await LemmaAudioService.playLemma(lemmaId: lemmaId, audioPath: audioPath, forceRegenerate: regenerate);
  return played;
}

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

  test('a clip on the device is played without a request', () async {
    await LemmaClipStore.write(42, Uint8List.fromList([1, 2, 3]));
    final played = await playAndCapture(lemmaId: 42, audioPath: 'https://media.talivo.org/a/42.mp3');
    expect(played, isA<BytesSource>());
    expect((played! as BytesSource).bytes, [1, 2, 3]);
    expect(requests, isEmpty);
  });

  test('a clip on the device is played for a lemma without a link too', () async {
    await LemmaClipStore.write(43, Uint8List.fromList([4]));
    final played = await playAndCapture(lemmaId: 43, audioPath: '');
    expect((played! as BytesSource).bytes, [4]);
    expect(requests, isEmpty);
  });

  test('without a clip on the device the link is played, and its bytes are kept', () async {
    answerClipRequestsWith(Uint8List.fromList([5]));
    final played = await playAndCapture(lemmaId: 44, audioPath: 'https://media.talivo.org/a/44.mp3');
    expect(played, isA<UrlSource>());
    await pumpEventQueue();
    expect(await LemmaClipStore.read(44), [5]);
  });

  test('regenerating a clip drops the stored one', () async {
    await LemmaClipStore.write(45, Uint8List.fromList([1]));
    answerClipRequestsWith(Uint8List.fromList([7]));
    await playAndCapture(lemmaId: 45, audioPath: '', regenerate: true);
    expect(await LemmaClipStore.read(45), [7]);
  });

  test('a regeneration that fails leaves no stored clip behind', () async {
    await LemmaClipStore.write(46, Uint8List.fromList([1]));
    answer = (_) async => http.Response('{"detail": "no"}', 500, headers: {'content-type': 'application/json'});
    await expectLater(playAndCapture(lemmaId: 46, audioPath: '', regenerate: true), throwsA(anything));
    expect(await LemmaClipStore.read(46), isNull);
  });

  test('what is fetched for a pack is on the device afterwards', () async {
    answerClipRequestsWith(Uint8List.fromList([9]));
    // More than the six lemmas a running lesson prefetches.
    await LearnControllerAudioHelper.keepPackAudio(packOf('new', lessons: 2, cardsEach: 4, lemmasFrom: 500));
    for (var id = 501; id <= 508; id++) {
      expect(await LemmaClipStore.read(id), [9], reason: 'lemma $id');
    }
    expect(requests, hasLength(8));
  });

  test('a clip that cannot be fetched does not stop the others', () async {
    answer = (request) async => request.url.path.endsWith('/601.mp3')
        ? http.Response('no', 500)
        : http.Response.bytes([9], 200);
    await LearnControllerAudioHelper.keepPackAudio(packOf('new', cardsEach: 2, lemmasFrom: 600));
    expect(await LemmaClipStore.read(601), isNull);
    expect(await LemmaClipStore.read(602), [9]);
  });
}
