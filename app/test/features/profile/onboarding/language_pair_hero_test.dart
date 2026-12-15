import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/onboarding/language_pair_hero.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

import '../../../support/pump_app.dart';

Language _lang(String code, String name) => Language(
      code: code,
      name: name,
      hasGender: false,
      hasMultipleArticles: false,
    );

void main() {
  testWidgets('shows a question mark until a learning language is picked',
      (tester) async {
    await tester.pumpWidget(localizedApp(
      LanguagePairHero(native: _lang('nl', 'Dutch'), learning: null),
    ));
    await tester.pumpAndSettle();
    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('turns the card over to the chosen language', (tester) async {
    final native = _lang('nl', 'Dutch');
    Language? learning;
    late StateSetter setOuter;
    await tester.pumpWidget(localizedApp(
      StatefulBuilder(builder: (context, setState) {
        setOuter = setState;
        return LanguagePairHero(native: native, learning: learning);
      }),
    ));
    setOuter(() => learning = _lang('de', 'German'));
    await tester.pumpAndSettle();
    expect(find.text('?'), findsNothing);
  });

  testWidgets('a variant in brackets gets its own line, never a broken word',
      (tester) async {
    await tester.pumpWidget(localizedApp(
      LanguagePairHero(native: _lang('en', 'English'), learning: _lang('pd', 'pd')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Arabic'), findsOneWidget);
    expect(find.text('(Palestinian)'), findsOneWidget);
  });
}
