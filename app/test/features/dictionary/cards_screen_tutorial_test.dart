import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Tips starts with a Cards intro, then My cards', (tester) async {
    final harness = _CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(TipsBadgeButton), findsOneWidget);

    await tester.tap(find.byType(TipsBadgeButton));
    await tester.pump();
    await tester.pump();

    final introParts = l10n.cardsTutorialIntro.split('\n\n');
    expect(find.text(introParts.first), findsOneWidget);
    expect(find.text(introParts.sublist(1).join('\n\n')), findsOneWidget);

    Future<void> nextExpects(String message) async {
      await tester.tap(find.text(l10n.commonTutorialNext));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(message), findsOneWidget);
    }

    await nextExpects(l10n.cardsTutorialMyCards);
    await nextExpects(l10n.learnTutorialDueButton);
  });

  testWidgets('My cards overlay has no Tips control', (tester) async {
    final harness = _CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await _pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(CardsMyCardsTitleBar),
        matching: find.byType(TipsBadgeButton),
      ),
      findsNothing,
    );
  });
}

Future<void> _pumpHubFrames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _CardsScreenHarness {
  _CardsScreenHarness()
      : auth = AuthProvider(),
        languages = LanguagesProvider(),
        connectivity = ConnectivityProvider(),
        lessonCompletion = LessonCompletionNotifier(),
        userCardsRefresh = UserCardsDataRefreshNotifier(),
        splashHold = SplashHoldProvider(),
        pendingCardsRefresh = PendingCardsRefreshBridge(),
        cardProcessing = CardProcessingStore() {
    topics = TopicsProvider(auth);
    cefrProgress = CefrProgressProvider(auth);
  }

  final AuthProvider auth;
  late final TopicsProvider topics;
  final LanguagesProvider languages;
  final ConnectivityProvider connectivity;
  late final CefrProgressProvider cefrProgress;
  final LessonCompletionNotifier lessonCompletion;
  final UserCardsDataRefreshNotifier userCardsRefresh;
  final SplashHoldProvider splashHold;
  final PendingCardsRefreshBridge pendingCardsRefresh;
  final CardProcessingStore cardProcessing;

  void dispose() {
    auth.dispose();
    topics.dispose();
    languages.dispose();
    connectivity.dispose();
    cefrProgress.dispose();
    lessonCompletion.dispose();
    userCardsRefresh.dispose();
    splashHold.dispose();
    pendingCardsRefresh.dispose();
    cardProcessing.dispose();
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<TopicsProvider>.value(value: topics),
          ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
          ChangeNotifierProvider<ConnectivityProvider>.value(
            value: connectivity,
          ),
          ChangeNotifierProvider<CefrProgressProvider>.value(
            value: cefrProgress,
          ),
          ChangeNotifierProvider<LessonCompletionNotifier>.value(
            value: lessonCompletion,
          ),
          ChangeNotifierProvider<UserCardsDataRefreshNotifier>.value(
            value: userCardsRefresh,
          ),
          ChangeNotifierProvider<SplashHoldProvider>.value(value: splashHold),
          ChangeNotifierProvider<PendingCardsRefreshBridge>.value(
            value: pendingCardsRefresh,
          ),
          ChangeNotifierProvider<CardProcessingStore>.value(
            value: cardProcessing,
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CardsScreen(isCurrentTab: false),
        ),
      ),
    );
    await _pumpHubFrames(tester);
  }
}
