import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/chat/presentation/controllers/talks_cefr_controller.dart';
import 'package:archipelago/src/features/chat/presentation/screens/chat_screen.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_loading_placeholder.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('talks shows pulsing placeholder before language is bound',
      (tester) async {
    final auth = AuthProvider();
    final languages = LanguagesProvider();
    final cefr = TalksCefrController();
    final cefrProgress = CefrProgressProvider(auth);
    addTearDown(auth.dispose);
    addTearDown(languages.dispose);
    addTearDown(cefr.dispose);
    addTearDown(cefrProgress.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
          ChangeNotifierProvider<TalksCefrController>.value(value: cefr),
          ChangeNotifierProvider<CefrProgressProvider>.value(
            value: cefrProgress,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: ChatScreen(isCurrentTab: true),
          ),
        ),
      ),
    );

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.byKey(const ValueKey<String>(TalksLoadingPlaceholder.keyName)),
      findsOneWidget,
    );
    expect(find.text(l10n.chatPickLanguage), findsNothing);
    expect(find.text('Application not found'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
