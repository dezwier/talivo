import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('current settings getter reflects updated widget values',
      (tester) async {
    Map<String, dynamic> Function()? getCurrentSettings;

    Widget buildSubject({
      required int cardsToLearn,
      required String cardMode,
    }) {
      return MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LessonStartWidget(
            cardCount: 1,
            totalConceptsCount: 1,
            filteredConceptsCount: 1,
            conceptsWithBothLanguagesCount: 1,
            conceptsWithoutCardsCount: 0,
            dueCardsCount: 1,
            cardsToLearn: cardsToLearn,
            cardMode: cardMode,
            onGetCurrentSettingsReady: (getter) {
              getCurrentSettings = getter;
            },
            isOnline: true,
          ),
        ),
      );
    }

    await tester.pumpWidget(
      buildSubject(cardsToLearn: 10, cardMode: 'learned'),
    );
    await tester.pump();

    expect(getCurrentSettings, isNotNull);
    expect(getCurrentSettings!(), {
      'cardsToLearn': 10,
      'cardMode': 'learned',
    });

    await tester.pumpWidget(
      buildSubject(cardsToLearn: 20, cardMode: 'practice'),
    );

    expect(getCurrentSettings!(), {
      'cardsToLearn': 20,
      'cardMode': 'practice',
    });
  });
}
