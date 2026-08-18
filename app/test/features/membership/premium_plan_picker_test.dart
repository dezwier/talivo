import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:archipelago/src/features/membership/data/subscription_purchase_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  test('startListening does not open the store plugin under flutter test', () {
    expect(
      () => SubscriptionPurchaseService.startListening(
        onVerifiedPurchase: ({
          required String store,
          required String purchaseToken,
          required String productId,
          required bool isRestore,
        }) async =>
            true,
      ),
      returnsNormally,
    );
  });

  test('premium product ids cover monthly and yearly', () {
    expect(kPremiumProductIds, {
      kPremiumMonthlyProductId,
      kPremiumYearlyProductId,
    });
    expect(kPremiumMonthlyProductId, 'talivo_premium_monthly');
    expect(kPremiumYearlyProductId, 'talivo_premium_yearly');
  });

  test('formatStorePrice ignores a glued dollar sign when currency is EUR', () {
    final product = ProductDetails(
      id: kPremiumMonthlyProductId,
      title: 'Monthly',
      description: 'Premium monthly',
      price: '\$3.99',
      rawPrice: 4.99,
      currencyCode: 'EUR',
      currencySymbol: '\$',
    );
    final formatted = SubscriptionPurchaseService.formatStorePrice(product)!;
    expect(formatted.contains('3.99'), isFalse);
    expect(
      formatted.contains('4.99') || formatted.contains('4,99'),
      isTrue,
    );
  });

  test('formatStorePrice prefers euro display over a USD currencyCode', () {
    final product = ProductDetails(
      id: kPremiumMonthlyProductId,
      title: 'Monthly',
      description: 'Premium monthly',
      price: '€4,99',
      rawPrice: 3.99,
      currencyCode: 'USD',
      currencySymbol: '\$',
    );
    expect(
      SubscriptionPurchaseService.formatStorePrice(product),
      '€4,99',
    );
  });

  test('formatStorePrice uses euro storefront when StoreKit reports USD dollars',
      () {
    final product = ProductDetails(
      id: kPremiumMonthlyProductId,
      title: 'Monthly',
      description: 'Premium monthly',
      price: '\$4.99',
      rawPrice: 4.99,
      currencyCode: 'USD',
      currencySymbol: '\$',
    );
    final formatted = SubscriptionPurchaseService.formatStorePrice(
      product,
      storefrontCountryCode: 'BEL',
    )!;
    expect(formatted.contains('\$'), isFalse);
    expect(
      formatted.contains('4.99') || formatted.contains('4,99'),
      isTrue,
    );
  });

  test('isUserCanceled recognizes a dismissed purchase sheet', () {
    expect(
      SubscriptionPurchaseService.isUserCanceled(
        const PurchaseCanceledException(),
      ),
      isTrue,
    );
    expect(
      SubscriptionPurchaseService.isUserCanceled(Exception('network')),
      isFalse,
    );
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
