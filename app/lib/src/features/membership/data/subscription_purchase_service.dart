import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// Product ID for the premium subscription (must match store product id).
const String kPremiumSubscriptionProductId = 'premium_monthly';

/// Handles store subscription purchase flow and returns the purchase token for backend registration.
class SubscriptionPurchaseService {
  static final InAppPurchase _inAppPurchase = InAppPurchase.instance;

  /// Check if in-app purchase is available on supported mobile platforms.
  static Future<bool> isAvailable() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return false;
    return _inAppPurchase.isAvailable();
  }

  /// Load subscription product details. Returns the ProductDetails if found.
  static Future<ProductDetails?> getProductDetails() async {
    final available = await isAvailable();
    if (!available) return null;
    final response = await _inAppPurchase.queryProductDetails({kPremiumSubscriptionProductId});
    if (response.notFoundIDs.isNotEmpty) return null;
    final list = response.productDetails;
    return list.isEmpty ? null : list.first;
  }

  /// Start the purchase flow. Returns the purchase token (serverVerificationData) on success.
  /// Throws on error or cancellation.
  static Future<String> purchase() async {
    final product = await getProductDetails();
    if (product == null) {
      throw Exception(
        'Subscription not available. Make sure the app is installed from the App Store or Play Store.',
      );
    }

    final completer = Completer<String>();
    StreamSubscription<List<PurchaseDetails>>? sub;

    sub = _inAppPurchase.purchaseStream.listen(
      (purchases) {
        for (final purchase in purchases) {
          if (purchase.productID != kPremiumSubscriptionProductId) continue;
          switch (purchase.status) {
            case PurchaseStatus.purchased:
            case PurchaseStatus.restored:
              final token = purchase.verificationData.serverVerificationData;
              if (token.isNotEmpty) {
                if (!completer.isCompleted) completer.complete(token);
              }
              break;
            case PurchaseStatus.error:
              if (!completer.isCompleted) {
                completer.completeError(
                  purchase.error != null
                      ? Exception(purchase.error!.message)
                      : Exception('Purchase failed'),
                );
              }
              break;
            case PurchaseStatus.canceled:
              if (!completer.isCompleted) {
                completer.completeError(Exception('Purchase canceled'));
              }
              break;
            case PurchaseStatus.pending:
              break;
          }
        }
      },
      onError: (e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
    );

    await _inAppPurchase.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );

    try {
      final token = await completer.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () => throw Exception('Purchase timed out'),
      );
      return token;
    } finally {
      await sub.cancel();
    }
  }
}
