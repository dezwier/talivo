String normalizeIpa(String? rawIpa) {
  if (rawIpa == null) return '';
  var normalized = rawIpa.trim();
  if (normalized.isEmpty) return '';

  // Strip common transcription delimiters from both sides.
  normalized = normalized.replaceFirst(RegExp(r'^[\/\[]+'), '');
  normalized = normalized.replaceFirst(RegExp(r'[\/\]]+$'), '');

  return normalized.trim();
}

String? normalizeIpaOrNull(String? rawIpa) {
  final normalized = normalizeIpa(rawIpa);
  return normalized.isEmpty ? null : normalized;
}

String formatIpaForDisplay(String? rawIpa) {
  final normalized = normalizeIpa(rawIpa);
  if (normalized.isEmpty) return '';
  return '/$normalized/';
}
