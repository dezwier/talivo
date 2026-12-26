import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_language_dropdown.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/onboarding/language_pair_hero.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import '../../../support/pump_app.dart';

Language _lang(String code, String name) =>
    Language(code: code, name: name, hasGender: false, hasMultipleArticles: false);

void main() {
  testWidgets('a tap on a big language card opens its dropdown', (tester) async {
    final key = GlobalKey();
    final languages = [_lang('nl', 'Dutch'), _lang('de', 'German')];
    await tester.pumpWidget(localizedApp(
      Column(
        children: [
          LanguagePairHero(
            native: languages.first,
            learning: null,
            onLearningTap: () => openAuthLanguageDropdown(key),
          ),
          AuthLanguageDropdown(
            key: key,
            label: 'Learning',
            hint: 'Pick one',
            value: null,
            onChanged: (_) {},
            languages: languages,
            isLoading: false,
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('German'), findsNothing);

    await tester.tap(find.text('?'));
    await tester.pumpAndSettle();
    expect(find.text('German'), findsWidgets);
  });
}
