import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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
  testWidgets('scrollToTop returns the Learn sub-tab hub list to the start',
      (tester) async {
    final harness = _CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    final listFinder = find.byKey(const ValueKey<String>('learn-hub-list'));
    expect(listFinder, findsOneWidget);
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -300));
    await _pumpHubFrames(tester);
    expect(controller.offset, greaterThan(0));

    harness.key.currentState!.scrollToTop();
    await _pumpHubFrames(tester);
    expect(controller.offset, 0);
  });

  testWidgets('Show cards opens My cards and dismiss closes it',
      (tester) async {
    final harness = _CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await _pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-my-cards-dismiss')));
    await tester.pump();
    await _pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );
  });

  testWidgets('left-edge swipe dismisses My cards', (tester) async {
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

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await _pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );
  });

  testWidgets('My cards title bar is in the card list, not a pinned bar',
      (tester) async {
    final harness = _CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await _pumpHubFrames(tester);

    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(CardsMyCardsTitleBar),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      ),
      findsOneWidget,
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

  final GlobalKey<CardsScreenState> key = GlobalKey<CardsScreenState>();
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
    tester.view.physicalSize = const Size(400, 700);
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
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CardsScreen(key: key, isCurrentTab: false),
        ),
      ),
    );
    await _pumpHubFrames(tester);
  }
}
