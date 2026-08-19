/// Client-side gate so accidental taps never hit STT.
///
/// Amplitude is only a reject signal when [peakDb] was sampled *during* the
/// take. A single reading at stop is the current level, not a peak — pass
/// null rather than that snapshot. Quiet speech is often -40 to -55 dBFS.
const kChatMinSpeechBytes = 1500;
const kChatMinSpeechDuration = Duration(milliseconds: 700);
const kChatSilencePeakDb = -52.0;

bool chatClipHasSpeech({
  required int byteCount,
  required Duration duration,
  double? peakDb,
}) {
  if (byteCount < kChatMinSpeechBytes) return false;
  if (duration < kChatMinSpeechDuration) return false;
  final peak = usableRecordingPeakDb(peakDb);
  if (peak != null && peak < kChatSilencePeakDb) return false;
  return true;
}

double? usableRecordingPeakDb(double? value) {
  if (value == null || !value.isFinite || value == 0) return null;
  return value;
}

/// Keeps the loudest usable dBFS sample. Ignores 0 / non-finite platform noise.
double? mergeRecordingPeakDb(double? currentPeak, double candidate) {
  final next = usableRecordingPeakDb(candidate);
  if (next == null) return currentPeak;
  if (currentPeak == null) return next;
  return next > currentPeak ? next : currentPeak;
}

bool isSilentRecordingMessage(String? message) {
  final text = (message ?? '').toLowerCase();
  if (text.isEmpty) return false;
  return text.contains('could not hear') ||
      text.contains('try speaking again') ||
      text.contains('could not transcribe');
}
