import 'package:archipelago/src/constants/visible_language_scripts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('visibleLanguageScriptRows excludes hiragana and show_in_app false', () {
    final rows = visibleLanguageScriptRows([
      {'script_code': 'latin_translit', 'script_name': 'Latin'},
      {'script_code': 'kanji', 'script_name': 'Kanji'},
      {'script_code': 'hiragana', 'script_name': 'Hiragana'},
      {'script_code': 'katakana', 'script_name': 'Katakana', 'show_in_app': false},
    ]);
    expect(rows.map((r) => r['script_code']).toList(), ['latin_translit', 'kanji']);
  });
}
