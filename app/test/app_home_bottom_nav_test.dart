import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/learning_language_fan.dart';
import 'package:archipelago/src/common_widgets/learning_language_picker.dart';
import 'package:archipelago/src/common_widgets/learning_language_sheet.dart';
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

  testWidgets('with the flag as anchor the languages fan out above it; All languages asks for the sheet',
      (tester) async {
    final keys = List<GlobalKey>.generate(AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final flag = GlobalKey();
    final results = <String?>[];
    await tester.pumpWidget(localizedApp(bar(
      keys: keys,
      labels: [],
      flagAnchor: flag,
      onLanguageTap: (context) async {
        final box = flag.currentContext!.findRenderObject()! as RenderBox;
        results.add(await showLearningLanguageFan(
          context,
          anchor: box.localToGlobal(Offset.zero) & box.size,
          languages: [_language('it', 'Italian'), _language('lt', 'Lithuanian')],
          selectedCode: 'it',
        ));
      },
    )));
    final flagRect = tester.getRect(find.byKey(flag));

    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)));
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.byKey(const ValueKey<String>(LearningLanguageFan.fanKey)), findsOneWidget);
    final it = tester.getRect(find.byKey(ValueKey<String>(LearningLanguageFan.rowKey('it'))));
    final lt = tester.getRect(find.byKey(ValueKey<String>(LearningLanguageFan.rowKey('lt'))));
    final all = tester.getRect(find.byKey(const ValueKey<String>(LearningLanguageFan.allKey)));
    // Stacked upwards from the flag, the current one nearest, their round flags over it.
    expect(it.bottom, lessThan(flagRect.top));
    expect(lt.bottom, lessThan(it.top));
    expect(all.bottom, lessThan(lt.top));
    expect((it.right - LearningLanguageFan.flagSize / 2 - flagRect.center.dx).abs(), lessThan(1));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.byKey(ValueKey<String>(LearningLanguageFan.rowKey('lt'))));
    await tester.pumpAndSettle();
    await open();
    await tester.tap(find.byKey(const ValueKey<String>(LearningLanguageFan.allKey)));
    await tester.pumpAndSettle();
    await open();
    await tester.tap(find.byKey(const ValueKey<String>(LearningLanguageFan.closeKey)));
    await tester.pumpAndSettle();
    expect(results, ['lt', LearningLanguageFan.allLanguages, null]);
    expect(find.byKey(const ValueKey<String>(LearningLanguageFan.fanKey)), findsNothing);
  });

  testWidgets('the fan holds the current language, then the others learned, most first', (tester) async {
    late List<String> codes;
    await tester.pumpWidget(localizedApp(Builder(builder: (context) {
      codes = fanLanguages(
        context,
        [_language('de', 'German'), _language('it', 'Italian'), _language('lt', 'Lithuanian'), _language('nl', 'Dutch')],
        'it',
        const {
          'lt': LanguageLearningSortMetrics(wordsLearned: 3),
          'nl': LanguageLearningSortMetrics(wordsLearned: 9),
          'it': LanguageLearningSortMetrics(wordsLearned: 1),
        },
      ).map((l) => l.code).toList();
      return const SizedBox();
    })));
    expect(codes, ['it', 'nl', 'lt']);
  });
}
