import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Settings → App help texts sit beside a 160 px control: on a phone that is
/// about 30 characters a line, and they may take two lines at most.
const _maxChars = 60;

const _descriptionKeys = [
  'settingsAppearanceDescription',
  'settingsAppLanguageDescription',
  'settingsNativeLanguageDescription',
  'settingsLearningLanguageDescription',
  'settingsExportsDescription',
  'settingsCourseResetDescription',
];

void main() {
  final arbs = Directory('lib/src/l10n')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb'));

  for (final arb in arbs) {
    test('settings help texts fit two lines: ${arb.uri.pathSegments.last}', () {
      final strings = jsonDecode(arb.readAsStringSync()) as Map<String, dynamic>;
      // A regional variant (app_en_US.arb) has only the texts that differ.
      final variant = RegExp(r'app_[a-z]+_[A-Z]+\.arb$').hasMatch(arb.path);
      for (final key in _descriptionKeys) {
        final text = strings[key] as String?;
        if (variant && text == null) continue;
        expect(text, isNotNull, reason: key);
        expect(text!.length, lessThanOrEqualTo(_maxChars),
            reason: '$key: "$text"');
      }
    });
  }
}
