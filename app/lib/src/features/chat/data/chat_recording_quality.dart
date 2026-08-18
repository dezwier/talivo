/// Client-side gate so silent or accidental taps never hit STT.
bool chatClipHasSpeech({
  required int byteCount,
  required Duration duration,
  double? peakDb,
}) {
  if (byteCount < 1500) return false;
  if (duration < const Duration(milliseconds: 450)) return false;
  if (peakDb != null && peakDb.isFinite && peakDb != 0 && peakDb < -46) {
    return false;
  }
  return true;
}

bool isSilentRecordingMessage(String? message) {
  final text = (message ?? '').toLowerCase();
  if (text.isEmpty) return false;
  return text.contains('could not hear') ||
      text.contains('try speaking again') ||
      text.contains('could not transcribe');
}
