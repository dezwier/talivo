import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'pump_app.dart';

/// The Cards or Learn tab with every provider they read; dispose after the test.
class CardsScreenHarness {
  CardsScreenHarness({
    this.kind = CardKind.words,
    User? user,
    List<Topic>? decks,
    List<KindSuggestion> suggestions = const [],
    ConnectivityProvider? connectivity,
  })  : auth = AuthProvider(),
        languages = LanguagesProvider(),
        connectivity = connectivity ?? ConnectivityProvider(),
        lessonCompletion = LessonCompletionNotifier(),
        splashHold = SplashHoldProvider(),
        cardProcessing = CardProcessingStore() {
    userCardsRefresh = UserCardsDataRefreshNotifier(signedInUserId: () => auth.currentUser?.id);
    if (user != null) auth.debugSetCurrentUserForTest(user);
    kindSuggestions = KindSuggestionProvider(auth, fetch: () async => suggestions);
    topics = TopicsProvider(
      auth,
      fetchTopics: decks == null ? null : ({int? userId}) async => decks,
    );
  }

  /// The subject of the Cards or Learn tab.
  final CardKind kind;

  final GlobalKey<CardsScreenState> key = GlobalKey<CardsScreenState>();
  final GlobalKey<LearnTabScreenState> learnKey =
      GlobalKey<LearnTabScreenState>();
  final AuthProvider auth;
  late final TopicsProvider topics;
  late final KindSuggestionProvider kindSuggestions;
  final LanguagesProvider languages;
  final ConnectivityProvider connectivity;
  final LessonCompletionNotifier lessonCompletion;
  late final UserCardsDataRefreshNotifier userCardsRefresh;
  final SplashHoldProvider splashHold;
  late final PendingCardsRefreshBridge pendingCardsRefresh = PendingCardsRefreshBridge(cardProcessing);
  final CardProcessingStore cardProcessing;
  final topicCountsRefresh = FilterSheetTopicCountsRefreshNotifier();

  void dispose() {
    auth.dispose();
    topics.dispose();
    kindSuggestions.dispose();
    languages.dispose();
    connectivity.dispose();
    lessonCompletion.dispose();
    userCardsRefresh.dispose();
    splashHold.dispose();
    pendingCardsRefresh.dispose();
    cardProcessing.dispose();
    topicCountsRefresh.dispose();
  }

  /// Pumps the Cards tab (or the Learn tab, with [learn], or [home]) at [size] and lets it settle.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(400, 700),
    Locale? locale,
    bool learn = false,
    bool isCurrentTab = false,
    Widget? home,
  }) async {
    setTestViewSize(tester, size);

    await pumpLocalizedApp(
      tester,
      home ??
          (learn
              ? LearnTabScreen(key: learnKey, kind: kind, isCurrentTab: isCurrentTab)
              : CardsScreen(key: key, kind: kind, isCurrentTab: isCurrentTab)),
      scaffold: false,
      locale: locale,
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<TopicsProvider>.value(value: topics),
        ChangeNotifierProvider<KindSuggestionProvider>.value(value: kindSuggestions),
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
        ),
        ChangeNotifierProvider<FilterSheetTopicCountsRefreshNotifier>.value(
          value: topicCountsRefresh,
        ),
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
