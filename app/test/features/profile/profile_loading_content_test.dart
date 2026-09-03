import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_loading_content.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('profile loading pulses bones without a live calendar',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: ProfileLoadingContent()),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(ProfileLoadingContent.keyName)),
      findsOneWidget,
    );
    expect(find.byType(ExerciseCalendarCard), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
