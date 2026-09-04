import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The title is a rich text of the tab name plus its brand word.
Finder _cardsTitle(AppLocalizations l10n) {
  return find.text(
    '${l10n.navCards}${ScreenTitleText.separator}'
    '${l10n.cefrTrackVocabularyTitle}',
    findRichText: true,
  );
}

void main() {
  test('greeting follows time of day', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 8)),
      l10n.cardsGreetingMorning,
    );
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 15)),
      l10n.cardsGreetingAfternoon,
    );
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 21)),
      l10n.cardsGreetingEvening,
    );
  });

  test('keep-moving line uses the learning language name', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      cardsHubKeepMovingLabel(l10n, 'Lithuanian'),
      'Keep your Lithuanian moving',
    );
    expect(
      cardsHubKeepMovingLabel(l10n, null),
      l10n.cardsKeepMovingGeneric,
    );
  });

  testWidgets('header shows Cards, greeting, and keep-moving titles',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            selected: CardsHubTab.learn,
            onChanged: (_) {},
            onTipsPressed: () {},
            now: DateTime(2026, 9, 1, 15),
            languageNameOverride: 'Lithuanian',
            languageCodeOverride: 'lt',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CardsHubHeader));
    final l10n = AppLocalizations.of(context)!;

    expect(_cardsTitle(l10n), findsOneWidget);
    expect(find.byIcon(Icons.view_carousel_rounded), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.byTooltip(l10n.learnHowToUseLearn), findsOneWidget);
    expect(find.text(l10n.cardsGreetingAfternoon), findsOneWidget);
    expect(find.text('Keep your Lithuanian moving'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(ScreenTitleText)).dy,
      lessThan(tester.getTopLeft(find.byType(CardsHubTabBar)).dy),
    );
    expect(
      tester.getTopLeft(find.byType(CardsHubTabBar)).dy,
      lessThan(tester.getTopLeft(find.text(l10n.cardsGreetingAfternoon)).dy),
    );
  });

  testWidgets('My cards header omits the greeting', (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            selected: CardsHubTab.myCards,
            onChanged: (_) {},
            showGreeting: false,
            onTipsPressed: () {},
            tipsTooltip: en.dictionaryHowToUseDictionary,
            now: DateTime(2026, 9, 1, 15),
            languageNameOverride: 'Lithuanian',
            languageCodeOverride: 'lt',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CardsHubHeader));
    final l10n = AppLocalizations.of(context)!;

    expect(_cardsTitle(l10n), findsOneWidget);
    expect(find.byIcon(Icons.view_carousel_rounded), findsOneWidget);
    expect(find.byType(CardsHubTabBar), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.byTooltip(l10n.dictionaryHowToUseDictionary), findsOneWidget);
    expect(find.text(l10n.cardsGreetingAfternoon), findsNothing);
    expect(find.text('Keep your Lithuanian moving'), findsNothing);
    expect(find.byType(LanguageFlagWidget), findsNothing);
  });

  testWidgets('the CEFR track sits between the title row and the toggle',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            selected: CardsHubTab.learn,
            onChanged: (_) {},
            onTipsPressed: () {},
            now: DateTime(2026, 9, 1, 15),
            languageNameOverride: 'Lithuanian',
            languageCodeOverride: 'lt',
            trackSection: const CefrProgressTrackCard(
              track: CefrTrackProgress(
                kind: CefrTrackKind.vocabulary,
                value: 700,
                level: 'A1',
                nextLevel: 'A2',
                nextThreshold: 1000,
              ),
              compact: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final track = find.byType(CefrProgressTrackCard);
    expect(track, findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(ScreenTitleText)).dy,
      lessThan(tester.getTopLeft(track).dy),
    );
    expect(
      tester.getTopLeft(track).dy,
      lessThan(tester.getTopLeft(find.byType(CardsHubTabBar)).dy),
    );
  });

  testWidgets('the header has no track section by default', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            selected: CardsHubTab.learn,
            onChanged: (_) {},
            languageNameOverride: 'Lithuanian',
            languageCodeOverride: 'lt',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CefrProgressTrackCard), findsNothing);
  });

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
