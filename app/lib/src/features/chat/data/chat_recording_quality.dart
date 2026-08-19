/// Client-side gate so accidental taps never hit STT.
///
/// Amplitude is only a reject signal when [peakDb] was sampled *during* the
/// take. A single reading at stop is the current level, not a peak — pass
/// null rather than that snapshot. Quiet speech is often -40 to -55 dBFS.
const kChatMinSpeechBytes = 1500;
const kChatMinSpeechDuration = Duration(milliseconds: 300);
const kChatSilencePeakDb = -60.0;

bool chatClipHasSpeech({
  required int byteCount,
  required Duration duration,
  double? peakDb,
}) {
  if (byteCount < kChatMinSpeechBytes) return false;
  if (duration < kChatMinSpeechDuration) return false;
  if (peakDb != null &&
      peakDb.isFinite &&
      peakDb != 0 &&
      peakDb < kChatSilencePeakDb) {
    return false;
  }
  return true;
}

/// Keeps the loudest usable dBFS sample. Ignores 0 / non-finite platform noise.
double? mergeRecordingPeakDb(double? currentPeak, double candidate) {
  if (!candidate.isFinite || candidate == 0) return currentPeak;
  if (currentPeak == null) return candidate;
  return candidate > currentPeak ? candidate : currentPeak;
}

bool isSilentRecordingMessage(String? message) {
  final text = (message ?? '').toLowerCase();
  if (text.isEmpty) return false;
  return text.contains('could not hear') ||
      text.contains('try speaking again') ||
      text.contains('could not transcribe');
}
