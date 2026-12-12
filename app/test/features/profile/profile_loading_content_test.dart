import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_languages_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_loading_content.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('profile loading shows the real cards, pulsing, without fetching',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      const ProfileLoadingContent(),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(ProfileLoadingContent.keyName)),
      findsOneWidget,
    );
    final calendar =
        tester.widget<ExerciseCalendarCard>(find.byType(ExerciseCalendarCard));
    expect(calendar.isLoading, isTrue);
    expect(find.byType(LearningLanguagesCard), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
