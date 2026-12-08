import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/top_app_bar.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('the level badge sits beside the title between logo and actions',
      (tester) async {
    const actionsKey = ValueKey<String>('hub-app-bar-actions');
    setTestViewSize(tester, const Size(360, 700));

    await pumpLocalizedApp(
      tester,
      Scaffold(
        appBar: TopAppBar(
          titleWidget: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScreenTitleText(
                  title: l10n.navCards,
                  brand: l10n.cefrTrackVocabularyTitle,
                  onDark: true,
                ),
                const SizedBox(width: 8),
                const CefrSkillLevelBadge(
                  track: CefrTrackProgress(
                    kind: CefrTrackKind.vocabulary,
                    xp: 1200,
                    level: 10,
                    xpIntoLevel: 40,
                    xpToNext: 160,
                  ),
                  onDark: true,
                ),
              ],
            ),
          ),
          onLogoPressed: () {},
          actions: const [
            SizedBox(key: actionsKey, width: 48, height: 40),
          ],
        ),
      ),
      scaffold: false,
      locale: const Locale('en'),
    );
    await tester.pumpAndSettle();

    final logo = tester.getRect(find.byType(AppLogo));
    final badge = tester.getRect(find.text(l10n.cefrTrackLevel(10)));
    final actions = tester.getRect(find.byKey(actionsKey));
    final title = tester.getRect(find.byType(ScreenTitleText));

    expect(title.right, lessThanOrEqualTo(badge.left + 0.5));
    expect(logo.right, lessThan(badge.left));
    expect(badge.right, lessThan(actions.left));
    expect(title.left, greaterThanOrEqualTo(logo.right - 0.5));
  });
}
