import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/learning_language_popup.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

import 'support/pump_app.dart';

Language _language(String code, String name) =>
    Language(code: code, name: name, hasGender: false, hasMultipleArticles: false);

void main() {
  Widget bar({
    required List<GlobalKey> keys,
    required List<String> labels,
    ValueChanged<int>? onTap,
    void Function(BuildContext context)? onLanguageTap,
    GlobalKey? flagAnchor,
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
          languageFlagAnchor: flagAnchor,
        ),
      );
    });
  }

  testWidgets('four items: the language on the left, then Cards, Learn, Profile, a key over each', (tester) async {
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
    final xs = [
      tester.getCenter(find.text('Italian')).dx,
      for (final label in labels.take(3)) tester.getCenter(find.text(label)).dx,
    ];
    expect(xs, [...xs]..sort(), reason: 'left to right: the language, Cards, Learn, Profile');
    expect(tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar)).currentIndex, 2,
        reason: 'Learn (tab 1) is the third item');
  });

  testWidgets('the language item opens one picker, grown out of the flag, not a tab', (tester) async {
    final keys = List<GlobalKey>.generate(AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final flag = GlobalKey();
    final tapped = <int>[];
    final results = <String?>[];
    await tester.pumpWidget(localizedApp(bar(
      keys: keys,
      labels: [],
      onTap: tapped.add,
      flagAnchor: flag,
      onLanguageTap: (context) async {
        final box = flag.currentContext!.findRenderObject()! as RenderBox;
        results.add(await showLearningLanguagePopup(
          context,
          anchor: box.localToGlobal(Offset.zero) & box.size,
          languages: [_language('it', 'Italian'), _language('lt', 'Lithuanian'), _language('nl', 'Dutch')],
          selectedCode: 'it',
          sortMetrics: const {'it': LanguageLearningSortMetrics(wordsLearned: 4)},
        ));
      },
    )));
    final flagRect = tester.getRect(find.byKey(flag));

    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)));
      await tester.pumpAndSettle();
    }

    await open();
    expect(tapped, isEmpty);
    expect(find.byKey(const ValueKey<String>(LearningLanguagePopup.popupKey)), findsOneWidget);
    // Every language once in its section, the one learned once more on top; above the flag.
    expect(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('it'))), findsNWidgets(2));
    expect(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('nl'))), findsOneWidget);
    final lt = tester.getRect(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('lt'))));
    expect(lt.bottom, lessThan(flagRect.top));
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));

    await tester.tap(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('lt'))));
    await tester.pumpAndSettle();
    await open();
    await tester.tap(find.byKey(const ValueKey<String>(LearningLanguagePopup.closeKey)));
    await tester.pumpAndSettle();
    expect(results, ['lt', null]);
    expect(find.byKey(const ValueKey<String>(LearningLanguagePopup.popupKey)), findsNothing);

    await tester.tap(find.text(AppLocalizations.of(tester.element(find.byType(AppHomeBottomNav)))!.navProfile));
    await tester.pump();
    expect(tapped, [2]);
  });
}
