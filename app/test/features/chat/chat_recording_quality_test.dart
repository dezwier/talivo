import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/data/chat_recording_quality.dart';

void main() {
  test('rejects short, tiny, or silent clips', () {
    expect(
      chatClipHasSpeech(
        byteCount: 80,
        duration: const Duration(seconds: 2),
      ),
      isFalse,
    );
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(milliseconds: 120),
      ),
      isFalse,
    );
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 2),
        peakDb: -80,
      ),
      isFalse,
    );
  });

  test('accepts a real spoken clip', () {
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 1),
        peakDb: -12,
      ),
      isTrue,
    );
  });

  test('ignores unsupported zero amplitude readings', () {
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 1),
        peakDb: 0,
      ),
      isTrue,
    );
  });
}
