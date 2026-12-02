import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../config.dart';
import '../data/app_state.dart';

/// One-time "Remove ads" purchase through Google Play Billing (MON-2).
/// Ownership is restored from Play on every launch when online and cached in
/// the local database, so it keeps working offline.
class BillingService extends ChangeNotifier {
  BillingService(this._app);

  final AppState _app;
  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  bool storeAvailable = false;
  ProductDetails? product;
  bool busy = false;
  String? error;

  String get priceLabel => product?.price ?? '₹99';

  Future<void> init() async {
    try {
      _sub = _iap.purchaseStream.listen(
        _onPurchases,
        onError: (Object e) {
          busy = false;
          error = 'Purchase failed. Please try again.';
          notifyListeners();
        },
      );
      storeAvailable = await _iap.isAvailable();
      if (!storeAvailable) {
        notifyListeners();
        return;
      }
      final resp = await _iap.queryProductDetails({AppConfig.removeAdsProductId});
      product = resp.productDetails.isEmpty ? null : resp.productDetails.first;
      notifyListeners();
      await _iap.restorePurchases();
    } catch (e) {
      debugPrint('Billing init failed: $e');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != AppConfig.removeAdsProductId) continue;
      switch (p.status) {
        case PurchaseStatus.pending:
          busy = true;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          busy = false;
          error = null;
          await _app.setAdsRemoved(true);
        case PurchaseStatus.error:
          busy = false;
          error = p.error?.message ?? 'Purchase failed.';
        case PurchaseStatus.canceled:
          busy = false;
      }
      if (p.pendingCompletePurchase) {
        await _iap.completePurchase(p);
      }
    }
    notifyListeners();
  }

  Future<void> buyRemoveAds() async {
    error = null;
    if (!storeAvailable || product == null) {
      error = 'Google Play is not available right now. Check your connection and try again.';
      notifyListeners();
      return;
    }
    busy = true;
    notifyListeners();
    try {
      await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product!));
    } catch (e) {
      busy = false;
      error = 'Could not start the purchase.';
      notifyListeners();
    }
  }

  Future<void> restore() async {
    if (!storeAvailable) {
      error = 'Google Play is not available right now.';
      notifyListeners();
      return;
    }
    await _iap.restorePurchases();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
