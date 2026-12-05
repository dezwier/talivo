import 'package:lfd_premium/lfd_premium.dart';

export 'package:lfd_premium/lfd_premium.dart';

/// Talivo's store products (App Store Connect and Play Console); both unlock Premium.
/// Purchases, restores and store prices come from the shared lfd_premium.
const String kPremiumMonthlyProductId = 'talivo_premium_monthly';
const String kPremiumYearlyProductId = 'talivo_premium_yearly';
const Set<String> kPremiumProductIds = {
  kPremiumMonthlyProductId,
  kPremiumYearlyProductId,
};

/// Call once in main(), before purchases start.
void configurePremiumProducts() {
  SubscriptionPurchaseService.productIds = kPremiumProductIds;
}
