import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

void main() {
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
}
