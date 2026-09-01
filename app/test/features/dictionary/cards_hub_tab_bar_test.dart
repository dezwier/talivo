import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Learn is selected by default and My cards switches the tab',
      (tester) async {
    var selected = CardsHubTab.learn;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return CardsHubTabBar(
                selected: selected,
                onChanged: (tab) => setState(() => selected = tab),
                cardCount: 12,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CardsHubTabBar));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.navLearn), findsOneWidget);
    expect(find.text(l10n.cardsMyCards), findsOneWidget);
    expect(find.text('12'), findsOneWidget);

    final learnSemantics = tester.getSemantics(
      find.byKey(const ValueKey<String>('cards-hub-tab-learn')),
    );
    expect(learnSemantics.hasFlag(SemanticsFlag.isSelected), isTrue);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-tab-my-cards')));
    await tester.pumpAndSettle();

    final myCardsSemantics = tester.getSemantics(
      find.byKey(const ValueKey<String>('cards-hub-tab-my-cards')),
    );
    expect(myCardsSemantics.hasFlag(SemanticsFlag.isSelected), isTrue);
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey<String>('cards-hub-tab-learn')),
          )
          .hasFlag(SemanticsFlag.isSelected),
      isFalse,
    );
  });
}
