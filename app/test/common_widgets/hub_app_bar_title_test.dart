import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/common_widgets/hub_app_bar_title.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/top_app_bar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('the hub title sits between logo and actions', (tester) async {
    const actionsKey = ValueKey<String>('hub-app-bar-actions');
    setTestViewSize(tester, const Size(360, 700));

    await pumpLocalizedApp(
      tester,
      Scaffold(
        appBar: TopAppBar(
          titleWidget: HubAppBarTitle(
            title: l10n.navCards,
            brand: l10n.hubCardsBrand,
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
    final actions = tester.getRect(find.byKey(actionsKey));
    final title = tester.getRect(find.byType(ScreenTitleText));

    expect(title.left, greaterThanOrEqualTo(logo.right - 0.5));
    expect(title.right, lessThanOrEqualTo(actions.left + 0.5));
  });
}
