import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/profile/presentation/screens/profile_screen.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _MockFirebaseAuth extends Mock implements FirebaseAuth {}

User _user() {
  return User(
    id: 9,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    langLearning: 'lt',
    createdAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('scrollToTop returns the profile list to the start',
      (tester) async {
    final key = GlobalKey<ProfileScreenState>();
    final auth = AuthProvider();
    final topics = TopicsProvider(auth);
    final languages = LanguagesProvider();
    final cefrProgress = CefrProgressProvider(auth);
    final languageActivity = LanguageActivityProvider(auth);
    final notifications = UserNotificationStore();
    final lessonCompletion = LessonCompletionNotifier();
    final firebase = _MockFirebaseAuth();
    when(() => firebase.userChanges()).thenAnswer((_) => const Stream.empty());
    when(() => firebase.currentUser).thenReturn(null);
    final account = AccountController(
      backend: auth,
      methods: const {SignInMethod.password, SignInMethod.google},
      auth: firebase,
    );
    addTearDown(account.dispose);
    addTearDown(auth.dispose);
    addTearDown(topics.dispose);
    addTearDown(languages.dispose);
    addTearDown(cefrProgress.dispose);
    addTearDown(languageActivity.dispose);
    addTearDown(notifications.dispose);
    addTearDown(lessonCompletion.dispose);

    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Let the provider finish restoring its (empty) saved session before
    // installing the logged-in user, otherwise the restore clears it.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    auth.debugSetCurrentUserForTest(_user());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<AccountController>.value(value: account),
          ChangeNotifierProvider<TopicsProvider>.value(value: topics),
          ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
          ChangeNotifierProvider<CefrProgressProvider>.value(
            value: cefrProgress,
          ),
          ChangeNotifierProvider<LanguageActivityProvider>.value(
            value: languageActivity,
          ),
          ChangeNotifierProvider<UserNotificationStore>.value(
            value: notifications,
          ),
          ChangeNotifierProvider<LessonCompletionNotifier>.value(
            value: lessonCompletion,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileScreen(
            key: key,
            // Avoids the network bootstrap this test has no backend for.
            isCurrentTab: false,
            themeMode: ThemeMode.light,
            onThemeModeChanged: (_) {},
          ),
        ),
      ),
    );

    // Profile keeps shimmering placeholders animating, so pump fixed frames.
    Future<void> pumpFrames() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await pumpFrames();

    final listFinder = find.byKey(const ValueKey<String>('profile-list'));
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
