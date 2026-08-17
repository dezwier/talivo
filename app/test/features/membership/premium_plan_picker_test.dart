import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/membership/data/subscription_purchase_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  test('premium product ids cover monthly and yearly', () {
    expect(kPremiumProductIds, {
      kPremiumMonthlyProductId,
      kPremiumYearlyProductId,
    });
    expect(kPremiumMonthlyProductId, 'talivo_premium_monthly');
    expect(kPremiumYearlyProductId, 'talivo_premium_yearly');
  });

  testWidgets('yearly plan is selected by default and monthly can be chosen', (
    tester,
  ) async {
    var selected = kPremiumYearlyProductId;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return PremiumPlanPicker(
                selectedProductId: selected,
                monthlyPrice: '€4.99',
                yearlyPrice: '€39.99',
                enabled: true,
                onSelected: (id) => setState(() => selected = id),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('€39.99'), findsOneWidget);
    expect(find.text('€4.99'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pump();
    expect(selected, kPremiumMonthlyProductId);
  });
}
