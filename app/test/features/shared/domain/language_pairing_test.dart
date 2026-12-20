import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/language.dart';

Language _lang(String code, [String? group]) => Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
      variantGroup: group,
    );

void main() {
  final en = _lang('en', 'english');
  final us = _lang('us', 'english');
  final fr = _lang('fr');
  final all = [en, us, fr];

  test('one language twice or two variants of one never pair', () {
    expect(en.canPairWith(fr), isTrue);
    expect(fr.canPairWith(us), isTrue);
    expect(en.canPairWith(us), isFalse);
    expect(us.canPairWith(en), isFalse);
    expect(fr.canPairWith(fr), isFalse);
  });

  test('languagesPairableWith leaves out the language and its variants', () {
    expect(languagesPairableWith(all, 'en').map((l) => l.code), ['fr']);
    expect(languagesPairableWith(all, 'fr').map((l) => l.code), ['en', 'us']);
    expect(languagesPairableWith(all, 'en', keep: 'us').map((l) => l.code), ['us', 'fr']);
    expect(languagesPairableWith(all, null), all);
  });

  test('variant_group comes from the API', () {
    final parsed = Language.fromJson({
      'code': 'br',
      'name': 'Portuguese (Brazil)',
      'variant_group': 'portuguese',
    });
    expect(parsed.variantGroup, 'portuguese');
    expect(Language.fromJson(parsed.toJson()).variantGroup, 'portuguese');
  });
}
