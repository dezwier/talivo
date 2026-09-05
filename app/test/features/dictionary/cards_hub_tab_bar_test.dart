import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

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

  test('intro line uses the learning language name', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      cardsHubIntroSubtitle(l10n, 'Lithuanian'),
      'Build your Lithuanian vocabulary',
    );
    expect(
      cardsHubIntroSubtitle(l10n, null),
      l10n.cardsHubIntroGeneric,
    );
  });

  testWidgets('header shows greeting with Tips, then My cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            onShowCards: () {},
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

    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.byTooltip(l10n.learnHowToUseLearn), findsOneWidget);
    expect(find.text(l10n.cardsGreetingAfternoon), findsOneWidget);
    expect(find.text('Build your Lithuanian vocabulary'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(find.byType(CardsHubMyCardsCard), findsOneWidget);
    expect(find.text(l10n.cardsMyCards), findsOneWidget);
    expect(find.text(l10n.cardsShowCards), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(HubGreeting)).dy,
      lessThan(tester.getTopLeft(find.byType(CardsHubMyCardsCard)).dy),
    );
    expect(
      tester.getTopLeft(find.text(l10n.cardsGreetingAfternoon)).dy,
      lessThan(tester.getTopLeft(find.byType(CardsHubMyCardsCard)).dy),
    );
  });

  testWidgets('the CEFR track sits between the greeting and My cards',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            onShowCards: () {},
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
      tester.getTopLeft(find.byType(HubGreeting)).dy,
      lessThan(tester.getTopLeft(track).dy),
    );
    expect(
      tester.getTopLeft(track).dy,
      lessThan(tester.getTopLeft(find.byType(CardsHubMyCardsCard)).dy),
    );
  });

  testWidgets('the header has no track section by default', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubHeader(
            onShowCards: () {},
            languageNameOverride: 'Lithuanian',
            languageCodeOverride: 'lt',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CefrProgressTrackCard), findsNothing);
  });

  testWidgets('Show cards invokes the callback', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsHubMyCardsCard(onShowCards: () => opened = true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();

    expect(opened, isTrue);
  });

  testWidgets('My cards card fades the collage in from the right',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CardsHubMyCardsCard(onShowCards: _noop),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect((image.image as AssetImage).assetName, kCardsMyCardsBannerAsset);
    expect(find.byType(ColorFiltered), findsNothing);

    final fade = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((decoration) => decoration.gradient)
        .whereType<LinearGradient>()
        .first;
    expect(fade.begin, Alignment.centerLeft);
    expect(fade.end, Alignment.centerRight);
    expect(fade.colors.first.a, 1.0);
    expect(fade.colors.last.a, closeTo(0.28, 0.01));
  });

  testWidgets('My cards title bar dismisses', (tester) async {
    var dismissed = false;
    final en = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardsMyCardsTitleBar(
            onDismiss: () => dismissed = true,
            onTipsPressed: () {},
            tipsTooltip: en.dictionaryHowToUseDictionary,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CardsMyCardsTitleBar));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.cardsMyCards), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.byTooltip(l10n.dictionaryHowToUseDictionary), findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-my-cards-dismiss')));
    await tester.pump();

    expect(dismissed, isTrue);
  });
}

void _noop() {}
