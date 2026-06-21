import 'dart:convert';

import 'package:archipelago/src/app_home.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'test-token',
      'current_user': jsonEncode({
        'id': 1,
        'username': 'tester',
        'email': 'tester@example.com',
        'lang_native': 'en',
        'lang_learning': 'es',
        'created_at': '2026-01-01T00:00:00Z',
      }),
    });
  });

  testWidgets(
    'logout transition does not notify splash during build',
    (tester) async {
      final authProvider = AuthProvider();
      final splashHoldProvider = SplashHoldProvider()..setInitialPageReady(true);

      await tester.pumpWidget(_wrapHome(
        authProvider: authProvider,
        splashHoldProvider: splashHoldProvider,
      ));
      await _pumpUntilAuthReady(tester, authProvider);

      expect(authProvider.isLoggedIn, isTrue);
      expect(tester.takeException(), isNull);

      await authProvider.logout();
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(authProvider.isLoggedIn, isFalse);
      expect(splashHoldProvider.isInitialPageReady, isTrue);
    },
  );
}

Widget _wrapHome({
  required AuthProvider authProvider,
  required SplashHoldProvider splashHoldProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeModeProvider()),
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
      ChangeNotifierProxyProvider<AuthProvider, TopicsProvider>(
        create: (context) => TopicsProvider(
          Provider.of<AuthProvider>(context, listen: false),
        ),
        update: (context, auth, previous) => previous ?? TopicsProvider(auth),
      ),
      ChangeNotifierProvider(create: (_) => LanguagesProvider()),
      ChangeNotifierProxyProvider<AuthProvider, LanguageActivityProvider>(
        create: (context) => LanguageActivityProvider(
          Provider.of<AuthProvider>(context, listen: false),
        ),
        update: (context, auth, previous) =>
            previous ?? LanguageActivityProvider(auth),
      ),
      ChangeNotifierProvider(create: (_) => CardProcessingStore()),
      ChangeNotifierProvider(create: (_) => PendingCardsRefreshBridge()),
      ChangeNotifierProvider(create: (_) => UserNotificationStore()),
      ChangeNotifierProvider(create: (_) => UserCardsDataRefreshNotifier()),
      ChangeNotifierProvider(
        create: (_) => FilterSheetTopicCountsRefreshNotifier(),
      ),
      ChangeNotifierProvider(create: (_) => LessonCompletionNotifier()),
      ChangeNotifierProvider<SplashHoldProvider>.value(
        value: splashHoldProvider,
      ),
      ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const TalivoAppHome(),
    ),
  );
}

Future<void> _pumpUntilAuthReady(
  WidgetTester tester,
  AuthProvider authProvider,
) async {
  for (var i = 0; i < 10 && authProvider.isInitializing; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}
