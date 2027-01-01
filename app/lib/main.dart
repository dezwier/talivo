import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lfd_errors/lfd_errors.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:lfd_notifications/lfd_notifications.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_app_check/lfd_app_check.dart';
import 'package:lfd_app_update/lfd_app_update.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/firebase_options.dart';
import 'package:archipelago/src/app.dart';
import 'package:archipelago/src/features/shared/providers/app_language_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/core/analytics/app_analytics.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';

/// Crash reporting (shared lfd_errors): the talivo-flutter Sentry project.
const _sentryDsn =
    'https://55b90d93620323bed2618903e0a2e951@o4510934646587392.ingest.de.sentry.io/4510934662316112';

/// OAuth web client of the talivo-367f8 Firebase project (public; client_type 3
/// in google-services.json). Google sign-in on Android needs it.
const _googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue: '713082101815-m6ojt1oebbbn5mqiefm1b1umg7atio62.apps.googleusercontent.com',
);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  StartupTrace.start();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  StartupTrace.mark('orientation_locked');
  // Use Android Photo Picker (no READ_MEDIA_IMAGES) for gallery picks on Android.
  final ImagePickerPlatform imagePickerImplementation =
      ImagePickerPlatform.instance;
  if (imagePickerImplementation is ImagePickerAndroid) {
    imagePickerImplementation.useAndroidPhotoPicker = true;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await LfdAppCheck.activate();
  await AppVersion.load();
  StartupTrace.mark('firebase_initialized');
  await LfdPush.setUp();
  configurePremiumProducts();
  StartupTrace.mark('push_runtime_initialized');

  // Appearance and UI language, before the first frame (shared lfd_settings).
  final settings = await AppSettings.load(
    languages: const ['en', 'en_US', 'nl', 'nl_NL', 'lt', 'de', 'es', 'it', 'pt', 'pt_PT', 'fr'],
  );

  // One account controller for the app; AuthProvider holds the Talivo session.
  final authProvider = AuthProvider();
  final account = AccountController(
    backend: authProvider,
    methods: {SignInMethod.password, SignInMethod.google, SignInMethod.apple},
    googleServerClientId: _googleWebClientId,
  );
  // Renew the 7-day app session from Firebase (SPEC.md Session); capped, so offline never blocks.
  await authProvider.initialized;
  await account.refreshSession();
  StartupTrace.mark('session_refreshed');
  // The UI language follows the user's native (or learning) language.
  final appLanguage = await AppLanguageProvider.load(authProvider, settings);
  unawaited(analytics.start()); // app_open, with the session's token when signed in

  final app = MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: authProvider),
      ChangeNotifierProvider.value(value: appLanguage),
      ChangeNotifierProvider.value(value: account),
      ChangeNotifierProxyProvider<AuthProvider, TopicsProvider>(
        create: (context) {
          final authProvider =
              Provider.of<AuthProvider>(context, listen: false);
          return TopicsProvider(authProvider);
        },
        update: (context, authProvider, previous) {
          return previous ?? TopicsProvider(authProvider);
        },
      ),
      ChangeNotifierProvider(create: (_) => LanguagesProvider()),
      ChangeNotifierProxyProvider<AuthProvider, LanguageActivityProvider>(
        create: (context) {
          final authProvider =
              Provider.of<AuthProvider>(context, listen: false);
          return LanguageActivityProvider(authProvider);
        },
        update: (context, authProvider, previous) {
          return previous ?? LanguageActivityProvider(authProvider);
        },
      ),
      // Symbols, Words or Rules, app-wide; Rules only for a pair with a course, Symbols only for
      // a language whose script has symbol cards.
      ChangeNotifierProvider(
        create: (_) => StudyModeProvider(
          authProvider,
          hasCourse: courseAvailabilityCheck(),
          hasSymbols: symbolsAvailabilityCheck(),
        ),
      ),
      ChangeNotifierProvider(create: (_) => CardProcessingStore()),
      ChangeNotifierProvider(
        create: (context) => PendingCardsRefreshBridge(context.read<CardProcessingStore>())),
      ChangeNotifierProvider(create: (context) => KindSuggestionProvider(context.read<AuthProvider>())),
      ChangeNotifierProvider(create: (_) => UserNotificationStore()),
      ChangeNotifierProvider(
        create: (_) => UserCardsDataRefreshNotifier(signedInUserId: () => authProvider.currentUser?.id),
      ),
      ChangeNotifierProvider(
        create: (_) => FilterSheetTopicCountsRefreshNotifier(),
      ),
      ChangeNotifierProvider(create: (_) => LessonCompletionNotifier()),
      ChangeNotifierProvider(create: (_) => SplashHoldProvider()),
      ChangeNotifierProvider(
        create: (_) => AppUpdate(
          fetchPolicy: () => ApiClient().get('/config/app-version'),
          appStoreUrl: 'https://apps.apple.com/app/id6760356077',
        )..start(),
      ),
      ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
    ],
    child: const FilterSheetTopicCountsRefreshScope(
      child: TalivoApp(),
    ),
  );

  StartupTrace.mark('run_app');
  await LfdErrors.run(app, dsn: _sentryDsn);
}
