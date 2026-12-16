import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LemmaAudioService.audioPathFor', () {
    test('keeps absolute CDN URLs so playback can GET bytes from R2', () {
      const url = 'https://media.talivo.org/assets/audio/42.mp3?v=1';
      expect(LemmaAudioService.audioPathFor(42, preferred: url), url);
    });

    test('falls back to the lemma asset path when no preferred URL is set', () {
      expect(
        LemmaAudioService.audioPathFor(42),
        '/assets/audio/42.mp3',
      );
    });
  });

  group('LemmaAudioService.playResolved', () {
    late List<String> played;

    setUp(() {
      played = [];
      LemmaAudioService.debugPlayUrl = (url) async => played.add(url);
    });
    tearDown(() => LemmaAudioService.debugPlayUrl = null);

    test('claims the player at the tap: busy while the URL is asked, then plays it', () async {
      final ask = Completer<String>();
      final playing = LemmaAudioService.playResolved(() => ask.future);
      expect(LemmaAudioService.playingLemmaIdNotifier.value, LemmaAudioService.otherClipId);
      ask.complete('https://media.example/a.mp3');
      await playing;
      expect(played, ['https://media.example/a.mp3']);
      expect(LemmaAudioService.playingLemmaIdNotifier.value, isNull);
    });

    test('a stop while the URL is asked (the learner moved on) plays nothing', () async {
      final ask = Completer<String>();
      final playing = LemmaAudioService.playResolved(() => ask.future);
      await LemmaAudioService.stop();
      expect(LemmaAudioService.playingLemmaIdNotifier.value, isNull);
      ask.complete('https://media.example/late.mp3');
      await playing;
      expect(played, isEmpty);
    });

    test('a slow older ask does not cut off a newer one', () async {
      final slow = Completer<String>();
      final first = LemmaAudioService.playResolved(() => slow.future);
      await LemmaAudioService.playResolved(() async => 'https://media.example/new.mp3');
      slow.complete('https://media.example/old.mp3');
      await first;
      expect(played, ['https://media.example/new.mp3']);
    });
  });
}
