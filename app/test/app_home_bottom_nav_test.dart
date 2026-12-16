import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/learning_language_sheet.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import 'support/pump_app.dart';

Language _language(String code, String name) =>
    Language(code: code, name: name, hasGender: false, hasMultipleArticles: false);

void main() {
  Widget bar({
    required List<GlobalKey> keys,
    required List<String> labels,
    ValueChanged<int>? onTap,
    void Function(BuildContext context)? onLanguageTap,
  }) {
    return Builder(builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      labels
        ..clear()
        ..addAll([l10n.navCards, l10n.navLearn, l10n.navProfile, 'Italian']);
      return Align(
        alignment: Alignment.bottomCenter,
        child: AppHomeBottomNav(
          currentIndex: 1,
          navPulseTicks: const [0, 0, 0],
          onTap: onTap ?? (_) {},
          l10n: l10n,
          languageCode: 'it',
          languageLabel: 'Italian',
          onLanguageTap: () => onLanguageTap?.call(context),
          itemKeys: keys,
        ),
      );
    });
  }

  testWidgets('four items: Cards, Learn, Profile and the language, a key over each', (tester) async {
    final keys = List<GlobalKey>.generate(AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final labels = <String>[];
    await tester.pumpWidget(localizedApp(bar(keys: keys, labels: labels)));

    expect(AppHomeBottomNav.itemCount, 4);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar)).items, hasLength(4));
    for (var i = 0; i < 4; i++) {
      final anchor = tester.getRect(find.byKey(keys[i]));
      final label = tester.getCenter(find.text(labels[i]));
      expect(anchor.contains(label), isTrue, reason: labels[i]);
    }
    expect(find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)), findsOneWidget);
  });

  testWidgets('the language item opens the learning-language sheet, not a tab', (tester) async {
    final keys = List<GlobalKey>.generate(AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final tapped = <int>[];
    String? picked;
    await tester.pumpWidget(localizedApp(bar(
      keys: keys,
      labels: [],
      onTap: tapped.add,
      onLanguageTap: (context) async {
        picked = await showLearningLanguageSheet(
          context,
          languages: [_language('it', 'Italian'), _language('lt', 'Lithuanian')],
          selectedCode: 'it',
        );
      },
    )));

    await tester.tap(find.text('Italian'));
    await tester.pumpAndSettle();
    expect(tapped, isEmpty);
    expect(find.byKey(const ValueKey<String>(LearningLanguageSheet.sheetKey)), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.byKey(ValueKey<String>(LearningLanguageSheet.rowKey('lt'))));
    await tester.pumpAndSettle();
    expect(picked, 'lt');

    await tester.tap(find.text(AppLocalizations.of(tester.element(find.byType(AppHomeBottomNav)))!.navProfile));
    await tester.pump();
    expect(tapped, [2]);
  });
}
