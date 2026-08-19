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
        duration: const Duration(milliseconds: 400),
        peakDb: -12,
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

  test('accepts quiet speech and unknown peaks', () {
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 1),
        peakDb: -50,
      ),
      isTrue,
    );
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 1),
      ),
      isTrue,
    );
    expect(
      chatClipHasSpeech(
        byteCount: 8000,
        duration: const Duration(seconds: 1),
        peakDb: 0,
      ),
      isTrue,
    );
  });

  test('mergeRecordingPeakDb keeps the loudest usable sample', () {
    expect(mergeRecordingPeakDb(null, 0), isNull);
    expect(mergeRecordingPeakDb(null, double.nan), isNull);
    expect(mergeRecordingPeakDb(null, -48), -48);
    expect(mergeRecordingPeakDb(-48, -22), -22);
    expect(mergeRecordingPeakDb(-22, -40), -22);
    expect(mergeRecordingPeakDb(-22, 0), -22);
  });
}
