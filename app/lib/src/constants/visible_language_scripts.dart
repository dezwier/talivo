/// Scripts hidden from learner-facing UI (filter chips, cards, lessons).
/// Mirrors API `script.show_in_app = false` (e.g. hiragana for TTS only).
const Set<String> hiddenLanguageScriptCodes = {'hiragana'};

/// Filter language script rows for filter sheets and similar learner UI.
List<Map<String, dynamic>> visibleLanguageScriptRows(
  List<Map<String, dynamic>> rows,
) {
  return rows.where((row) {
    if (row['show_in_app'] == false) return false;
    final code = (row['script_code'] as String? ?? '').trim().toLowerCase();
    return code.isNotEmpty && !hiddenLanguageScriptCodes.contains(code);
  }).toList();
}

bool isVisibleLanguageScriptCode(String? scriptCode) {
  final code = scriptCode?.trim().toLowerCase() ?? '';
  return code.isNotEmpty && !hiddenLanguageScriptCodes.contains(code);
}
