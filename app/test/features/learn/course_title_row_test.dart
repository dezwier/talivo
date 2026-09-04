import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_title_row.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('title row matches Cards: Course label and Tips', (tester) async {
    var tips = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseTitleRow(
            onTipsPressed: () => tips += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.text(
        '${l10n.navCourse}${ScreenTitleText.separator}'
        '${l10n.cefrTrackTheoryTitle}',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.route_rounded), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);

    await tester.tap(find.byType(TipsBadgeButton));
    expect(tips, 1);
  });
}
