import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_greeting.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('course greeting matches the Cards hub copy', (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CourseGreeting(
              now: DateTime(2026, 9, 1, 15),
              languageNameOverride: 'Italian',
              languageCodeOverride: 'it',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.cardsGreetingAfternoon), findsOneWidget);
    expect(find.text('Keep your Italian moving'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(find.byType(HubGreeting), findsOneWidget);
  });
}
