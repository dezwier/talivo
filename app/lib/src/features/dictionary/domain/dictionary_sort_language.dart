/// Language used for dictionary alphabetical ordering: same rule as the **front** face of
/// each card — prefer the learning ([targetLanguageCode]) language when it is visible,
/// otherwise the first visible language that is not native, otherwise the first visible.
String? frontFaceLanguageForAlphabeticalSort({
  required List<String> visibleLanguageCodesInOrder,
  String? sourceLanguageCode,
  String? targetLanguageCode,
}) {
  final fromVisibility = visibleLanguageCodesInOrder
      .where((code) => code.trim().isNotEmpty)
      .map((code) => code.trim().toLowerCase())
      .toList(growable: false);
  if (fromVisibility.isEmpty) return null;

  final source = sourceLanguageCode?.trim().toLowerCase();
  final target = targetLanguageCode?.trim().toLowerCase();

  if (target != null && fromVisibility.contains(target)) return target;
  if (source != null) {
    for (final code in fromVisibility) {
      if (code != source) return code;
    }
  }
  return fromVisibility.first;
}
