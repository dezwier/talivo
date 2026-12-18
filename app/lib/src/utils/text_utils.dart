/// Text helpers for learner-facing copy.
String ensureDescriptionCapitalized(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return trimmed;
  }

  final chars = trimmed.split('');
  for (var index = 0; index < chars.length; index++) {
    final char = chars[index];
    final upper = char.toUpperCase();
    final lower = char.toLowerCase();
    final isCasedLetter = upper != lower;
    if (!isCasedLetter) {
      continue;
    }
    if (char != upper) {
      chars[index] = upper;
      return chars.join();
    }
    return trimmed;
  }
  return trimmed;
}

String? normalizedDescriptionText(String? value) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  return ensureDescriptionCapitalized(trimmed);
}
