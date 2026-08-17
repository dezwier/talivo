import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// Store product id for the monthly premium subscription.
const String kPremiumMonthlyProductId = 'talivo_premium_monthly';

/// Store product id for the yearly premium subscription.
const String kPremiumYearlyProductId = 'talivo_premium_yearly';

/// Product ids that unlock the same Premium entitlement.
const Set<String> kPremiumProductIds = {
  kPremiumMonthlyProductId,
  kPremiumYearlyProductId,
};

/// Registers a verified store purchase with the backend. Returns true on success.
typedef SubscriptionRegisterCallback = Future<bool> Function({
  required String store,
  required String purchaseToken,
  required String productId,
});

/// Handles store subscription purchase, restore, and transaction completion.
class SubscriptionPurchaseService {
  static final InAppPurchase _inAppPurchase = InAppPurchase.instance;

  static StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  static SubscriptionRegisterCallback? _onVerifiedPurchase;
  static Completer<void>? _purchaseCompleter;
  static String? _pendingProductId;
  static Completer<bool>? _restoreCompleter;
  static Future<bool>? _restoreInFlight;
  static bool _handlingPurchases = false;

  /// Store name sent to POST /auth/subscription.
  static String get storeName {
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return 'app_store';
    }
    return 'google_play';
  }

  /// Check if in-app purchase is available on supported mobile platforms.
  static Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.macOS) {
      return false;
    }
    return _inAppPurchase.isAvailable();
  }

  /// Attach a process-lifetime purchase listener. Safe to call more than once.
  static void startListening({
    required SubscriptionRegisterCallback onVerifiedPurchase,
  }) {
    _onVerifiedPurchase = onVerifiedPurchase;
    if (_purchaseSub != null) return;
    _purchaseSub = _inAppPurchase.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: (Object error, StackTrace stack) {
        debugPrint('IAP purchaseStream error: $error');
        _failPending(error);
      },
    );
  }

  /// Load monthly and yearly product details. Missing ids are omitted.
  static Future<Map<String, ProductDetails>> getProductDetails() async {
    final available = await isAvailable();
    if (!available) return {};
    final response = await _inAppPurchase.queryProductDetails(kPremiumProductIds);
    final byId = <String, ProductDetails>{};
    for (final product in response.productDetails) {
      if (kPremiumProductIds.contains(product.id)) {
        byId[product.id] = product;
      }
    }
    return byId;
  }

  /// Start the purchase flow for [productId]. Completes after backend registration.
  static Future<void> purchase(String productId) async {
    if (!kPremiumProductIds.contains(productId)) {
      throw Exception('Unknown subscription product.');
    }
    final products = await getProductDetails();
    final product = products[productId];
    if (product == null) {
      throw Exception(
        'Subscription not available. Make sure the app is installed from the App Store or Play Store.',
      );
    }

    _purchaseCompleter = Completer<void>();
    _pendingProductId = productId;
    try {
      await _inAppPurchase.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      await _purchaseCompleter!.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () => throw Exception('Purchase timed out'),
      );
    } finally {
      _pendingProductId = null;
      _purchaseCompleter = null;
    }
  }

  /// Ask the store to replay existing subscriptions. Returns true if one registered.
  static Future<bool> restorePurchases() async {
    if (_restoreInFlight != null) return _restoreInFlight!;
    final available = await isAvailable();
    if (_restoreInFlight != null) return _restoreInFlight!;
    if (!available) {
      throw Exception(
        'Subscriptions are available when the app is installed from the App Store or Play Store.',
      );
    }
    final completer = Completer<bool>();
    _restoreCompleter = completer;
    final future = () async {
      try {
        await _inAppPurchase.restorePurchases();
        return await completer.future.timeout(
          const Duration(seconds: 20),
          onTimeout: () => false,
        );
      } finally {
        if (identical(_restoreCompleter, completer)) {
          _restoreCompleter = null;
        }
        _restoreInFlight = null;
      }
    }();
    _restoreInFlight = future;
    return future;
  }

  static Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    if (_handlingPurchases) {
      // Sequentialize overlapping batches so completePurchase stays ordered.
      await Future<void>.delayed(Duration.zero);
    }
    _handlingPurchases = true;
    try {
      for (final purchase in purchases) {
        await _handlePurchase(purchase);
      }
    } finally {
      _handlingPurchases = false;
    }
  }

  static Future<void> _handlePurchase(PurchaseDetails purchase) async {
    if (!kPremiumProductIds.contains(purchase.productID)) return;

    switch (purchase.status) {
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        final token = purchase.verificationData.serverVerificationData;
        if (token.isEmpty || _onVerifiedPurchase == null) {
          _failPending(Exception('Purchase verification data was empty.'));
          return;
        }
        final ok = await _onVerifiedPurchase!(
          store: storeName,
          purchaseToken: token,
          productId: purchase.productID,
        );
        if (ok) {
          if (purchase.pendingCompletePurchase) {
            await _inAppPurchase.completePurchase(purchase);
          }
          _succeedPending(purchase);
        } else {
          _failPending(
            Exception('Could not register the subscription. Try Restore purchases.'),
            productId: purchase.productID,
          );
        }
        break;
      case PurchaseStatus.error:
        if (purchase.pendingCompletePurchase) {
          await _inAppPurchase.completePurchase(purchase);
        }
        _failPending(
          purchase.error != null
              ? Exception(purchase.error!.message)
              : Exception('Purchase failed'),
          productId: purchase.productID,
        );
        break;
      case PurchaseStatus.canceled:
        if (purchase.pendingCompletePurchase) {
          await _inAppPurchase.completePurchase(purchase);
        }
        _failPending(Exception('Purchase canceled'), productId: purchase.productID);
        break;
      case PurchaseStatus.pending:
        break;
    }
  }

  static void _succeedPending(PurchaseDetails purchase) {
    if (_pendingProductId == purchase.productID &&
        _purchaseCompleter != null &&
        !_purchaseCompleter!.isCompleted) {
      _purchaseCompleter!.complete();
    }
    if (_restoreCompleter != null && !_restoreCompleter!.isCompleted) {
      _restoreCompleter!.complete(true);
    }
  }

  static void _failPending(Object error, {String? productId}) {
    if (_purchaseCompleter != null &&
        !_purchaseCompleter!.isCompleted &&
        (productId == null || productId == _pendingProductId)) {
      _purchaseCompleter!.completeError(error);
    }
  }
}
