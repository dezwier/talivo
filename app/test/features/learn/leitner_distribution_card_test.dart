import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('shows group labels and splits New when over 100',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;

    final dist = LeitnerDistribution(
      languageCode: 'en',
      distribution: [
        LeitnerBinData(bin: 1, count: 3, countDue: 0, countNotDue: 3),
        LeitnerBinData(bin: 4, count: 2, countDue: 0, countNotDue: 2),
        LeitnerBinData(bin: 6, count: 2, countDue: 0, countNotDue: 2),
        LeitnerBinData(bin: 8, count: 5, countDue: 0, countNotDue: 5),
      ],
      newConceptsCount: 150,
      graduationBin: 8,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LeitnerDistributionCard(
            distribution: dist,
            userId: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(LeitnerDistributionCard));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.learnBinGroupNew), findsOneWidget);
    expect(find.text(l10n.learnBinGroupLearning), findsOneWidget);
    expect(find.text(l10n.learnBinGroupFamiliar), findsOneWidget);
    expect(find.text(l10n.learnBinGroupStrong), findsOneWidget);
    expect(find.text(l10n.learnBinGroupMastered), findsOneWidget);
    expect(find.text('N'), findsNWidgets(2));
    expect(find.text('100'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
  });

  testWidgets('axis badges keep stack color when due cards dominate',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;

    final dist = LeitnerDistribution(
      languageCode: 'en',
      distribution: [
        LeitnerBinData(bin: 2, count: 9, countDue: 7, countNotDue: 2),
      ],
      newConceptsCount: 0,
      graduationBin: 8,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LeitnerDistributionCard(
            distribution: dist,
            userId: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final badge = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('2'),
            matching: find.byType(Container),
          )
          .first,
    );
    final color = (badge.decoration as BoxDecoration).color;
    expect(color, LeitnerBinChrome.learningBlue);
    expect(color, isNot(LeitnerBinChrome.dueOrange));

    final card = tester.getRect(find.byType(LeitnerDistributionCard));
    expect(
        tester.getTopLeft(find.text('9')).dy, greaterThanOrEqualTo(card.top));
  });

  testWidgets('small stacks draw counted cards plus a tuck behind badges',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;

    final dist = LeitnerDistribution(
      languageCode: 'en',
      distribution: [
        LeitnerBinData(bin: 3, count: 2, countDue: 0, countNotDue: 2),
      ],
      newConceptsCount: 0,
      graduationBin: 8,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LeitnerDistributionCard(
            distribution: dist,
            userId: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('leitner-stripe-');
      }),
      findsNWidgets(LeitnerBinChrome.stackStripeCount(2)),
    );
  });
}
