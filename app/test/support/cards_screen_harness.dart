import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'pump_app.dart';

/// The Cards or Learn tab with every provider they read; dispose after the test.
class CardsScreenHarness {
  CardsScreenHarness()
      : auth = AuthProvider(),
        languages = LanguagesProvider(),
        connectivity = ConnectivityProvider(),
        lessonCompletion = LessonCompletionNotifier(),
        userCardsRefresh = UserCardsDataRefreshNotifier(),
        splashHold = SplashHoldProvider(),
        pendingCardsRefresh = PendingCardsRefreshBridge(),
        cardProcessing = CardProcessingStore() {
    topics = TopicsProvider(auth);
  }

  final GlobalKey<CardsScreenState> key = GlobalKey<CardsScreenState>();
  final GlobalKey<LearnTabScreenState> learnKey =
      GlobalKey<LearnTabScreenState>();
  final AuthProvider auth;
  late final TopicsProvider topics;
  final LanguagesProvider languages;
  final ConnectivityProvider connectivity;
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
    lessonCompletion.dispose();
    userCardsRefresh.dispose();
    splashHold.dispose();
    pendingCardsRefresh.dispose();
    cardProcessing.dispose();
  }

  /// Pumps the Cards tab (or the Learn tab, with [learn]) at [size] and lets it settle.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(400, 700),
    Locale? locale,
    bool learn = false,
  }) async {
    setTestViewSize(tester, size);

    await pumpLocalizedApp(
      tester,
      learn
          ? LearnTabScreen(key: learnKey, isCurrentTab: false)
          : CardsScreen(key: key, isCurrentTab: false),
      scaffold: false,
      locale: locale,
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<TopicsProvider>.value(value: topics),
        ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
        ChangeNotifierProvider<ConnectivityProvider>.value(
          value: connectivity,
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
        )
      ],
    );
    await pumpHubFrames(tester);
  }
}

/// Eight 100 ms frames: enough for the Cards hub's staged loading.
Future<void> pumpHubFrames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
