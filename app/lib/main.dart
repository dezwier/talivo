import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:lfd_push/lfd_push.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_app_update/lfd_app_update.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/firebase_options.dart';
import 'package:archipelago/src/app.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';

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
  StartupTrace.mark('firebase_initialized');
  await LfdPush.setUp();
  configurePremiumProducts();
  StartupTrace.mark('push_runtime_initialized');

  // Crash logging: DSN from --dart-define=SENTRY_DSN=... or assets/config/sentry_dsn.txt. Empty = disabled.
  String sentryDsn =
      const String.fromEnvironment('SENTRY_DSN', defaultValue: '');
  if (sentryDsn.isEmpty) {
    try {
      sentryDsn =
          (await rootBundle.loadString('assets/config/sentry_dsn.txt')).trim();
    } catch (_) {
      sentryDsn = '';
    }
  }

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

  final app = MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AppLocaleProvider()),
      ChangeNotifierProvider(create: (_) => ThemeModeProvider()),
      ChangeNotifierProvider.value(value: authProvider),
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
      ChangeNotifierProvider(create: (_) => CardProcessingStore()),
      ChangeNotifierProvider(create: (_) => PendingCardsRefreshBridge()),
      ChangeNotifierProvider(create: (_) => UserNotificationStore()),
      ChangeNotifierProvider(create: (_) => UserCardsDataRefreshNotifier()),
      ChangeNotifierProvider(
        create: (_) => FilterSheetTopicCountsRefreshNotifier(),
      ),
      ChangeNotifierProvider(create: (_) => LessonCompletionNotifier()),
      ChangeNotifierProxyProvider<AuthProvider, CefrProgressProvider>(
        create: (context) => CefrProgressProvider(
          Provider.of<AuthProvider>(context, listen: false),
          lessonCompletionNotifier:
              Provider.of<LessonCompletionNotifier>(context, listen: false),
          userCardsDataRefreshNotifier:
              Provider.of<UserCardsDataRefreshNotifier>(
            context,
            listen: false,
          ),
        ),
        update: (context, authProvider, previous) {
          return previous ??
              CefrProgressProvider(
                authProvider,
                lessonCompletionNotifier: Provider.of<LessonCompletionNotifier>(
                    context,
                    listen: false),
                userCardsDataRefreshNotifier:
                    Provider.of<UserCardsDataRefreshNotifier>(
                  context,
                  listen: false,
                ),
              );
        },
      ),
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

  // appRunner must call runApp in the same zone as WidgetsFlutterBinding.ensureInitialized (no extra runZonedGuarded).
  // Skip Sentry in debug: hot-reload exceptions (e.g. ticker misuse) flood the transport.
  if (sentryDsn.isNotEmpty && !kDebugMode) {
    StartupTrace.mark('run_app_via_sentry');
    await SentryFlutter.init(
      (options) {
        options.dsn = sentryDsn;
        options.tracesSampleRate = 0;
        options.environment = kDebugMode ? 'development' : 'production';
        options.release = 'archipelago@$appVersion';
      },
      appRunner: () => runApp(app),
    );
  } else {
    StartupTrace.mark('run_app_direct');
    runApp(app);
  }
}
