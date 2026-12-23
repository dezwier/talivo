import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../support/pump_app.dart';

ProductDetails _product(String id, double price, {String currency = 'EUR'}) => ProductDetails(
      id: id,
      title: id,
      description: '',
      price: '€$price',
      rawPrice: price,
      currencyCode: currency,
      currencySymbol: '€',
    );

void main() {
  final monthly = _product(kPremiumMonthlyProductId, 5);
  final yearly = _product(kPremiumYearlyProductId, 36);

  Future<void> pump(WidgetTester tester, {Map<String, int> trialDays = const {}}) => pumpLocalizedApp(
        tester,
        PremiumPaywallCta(
          products: {monthly.id: monthly, yearly.id: yearly},
          productsLoading: false,
          selectedProductId: kPremiumYearlyProductId,
          trialDays: trialDays,
          isBusy: false,
          onSelectPlan: (_) {},
          onSubscribe: () {},
          onRestore: () {},
        ),
        scrollable: true,
        size: const Size(400, 900),
      );

  test('the saving of a year; none across currencies or when it is small', () {
    expect(PremiumPaywallCta.yearlySaving(monthly, yearly), 40);
    expect(PremiumPaywallCta.yearlySaving(monthly, _product('y', 59)), isNull);
    expect(PremiumPaywallCta.yearlySaving(monthly, _product('y', 36, currency: 'USD')), isNull);
    expect(PremiumPaywallCta.yearlySaving(null, yearly), isNull);
  });

  testWidgets('no trial in the store: Get Premium, no word about a trial', (tester) async {
    await pump(tester);
    expect(find.text('Get Premium'), findsOneWidget);
    expect(find.text('Save 40%'), findsOneWidget);
    expect(find.text('€3.00 per month'), findsOneWidget);
    expect(find.textContaining('days free'), findsNothing);
  });

  testWidgets('a trial: the button says it, and what comes after it', (tester) async {
    await pump(tester, trialDays: {kPremiumYearlyProductId: 7});
    expect(find.text('Try 7 days free'), findsOneWidget);
    expect(find.text('Get Premium'), findsNothing);
    expect(find.textContaining('7 days free, then €36.0 per year.'), findsOneWidget);
  });
}
