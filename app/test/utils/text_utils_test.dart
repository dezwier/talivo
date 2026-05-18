import 'package:archipelago/src/utils/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ensureDescriptionCapitalized uppercases first cased letter', () {
    expect(ensureDescriptionCapitalized('a short definition'), 'A short definition');
  });

  test('ensureDescriptionCapitalized skips leading punctuation', () {
    expect(
      ensureDescriptionCapitalized('"a quoted definition"'),
      '"A quoted definition"',
    );
  });

  test('normalizedDescriptionText returns null for blank input', () {
    expect(normalizedDescriptionText(null), isNull);
    expect(normalizedDescriptionText('   '), isNull);
  });
}
