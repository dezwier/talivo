import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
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
  testWidgets(
      'scrollToTop returns the Learn sub-tab hub list to the start',
      (tester) async {
    final key = GlobalKey<CardsScreenState>();
    final auth = AuthProvider();
    final topics = TopicsProvider(auth);
    final languages = LanguagesProvider();
    final connectivity = ConnectivityProvider();
    final cefrProgress = CefrProgressProvider(auth);
    final lessonCompletion = LessonCompletionNotifier();
    final userCardsRefresh = UserCardsDataRefreshNotifier();
    final splashHold = SplashHoldProvider();
    final pendingCardsRefresh = PendingCardsRefreshBridge();
    final cardProcessing = CardProcessingStore();
    addTearDown(auth.dispose);
    addTearDown(topics.dispose);
    addTearDown(languages.dispose);
    addTearDown(connectivity.dispose);
    addTearDown(cefrProgress.dispose);
    addTearDown(lessonCompletion.dispose);
    addTearDown(userCardsRefresh.dispose);
    addTearDown(splashHold.dispose);
    addTearDown(pendingCardsRefresh.dispose);
    addTearDown(cardProcessing.dispose);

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
          // Logged-out hubs render sample data without kicking off the
          // network bootstrap that this test has no backend for.
          home: CardsScreen(key: key, isCurrentTab: false),
        ),
      ),
    );
    // The hub keeps a progress indicator animating, so settle by pumping frames.
    Future<void> pumpFrames() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await pumpFrames();

    final listFinder = find.byKey(const ValueKey<String>('learn-hub-list'));
    expect(listFinder, findsOneWidget);
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -300));
    await pumpFrames();
    expect(controller.offset, greaterThan(0));

    key.currentState!.scrollToTop();
    await pumpFrames();
    expect(controller.offset, 0);
  });
}
