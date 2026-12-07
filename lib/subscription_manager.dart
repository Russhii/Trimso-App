import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SubscriptionManager {
  SubscriptionManager._();
  static final SubscriptionManager instance = SubscriptionManager._();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  
  // Toggle Mock Billing for local testing without developer accounts
  bool useMock = true;
  dynamic _pendingSalonId;

  Function(String tier)? onPurchaseSuccess;
  Function(String error)? onPurchaseFailed;

  static const Set<String> productIds = {
    'com.trimso.promoted_basic_monthly',
    'com.trimso.premium_spotlight_monthly',
    'com.trimso.elite_spotlight_monthly'
  };

  void initialize() {
    if (!useMock) {
      final Stream<List<PurchaseDetails>> purchaseUpdated = _iap.purchaseStream;
      _subscription = purchaseUpdated.listen(
        _onPurchaseUpdate,
        onError: (err) => onPurchaseFailed?.call(err.toString()),
      );
    }
  }

  void dispose() {
    _subscription?.cancel();
  }

  // Load available products from store or returns mock details if mock is active
  Future<List<ProductDetails>> loadProducts() async {
    if (useMock) {
      return [
        MockProductDetails(
          id: 'com.trimso.promoted_basic_monthly',
          title: 'Promoted Basic',
          description: 'Featured Teal badge and 1.2x search weighting boost',
          price: '₹100/mo',
          rawPrice: 100.0,
          currencyCode: 'INR',
        ),
        MockProductDetails(
          id: 'com.trimso.premium_spotlight_monthly',
          title: 'Premium Spotlight',
          description: 'Sparkling orange borders, 1.5x search weighting boost and custom banners',
          price: '₹200/mo',
          rawPrice: 200.0,
          currencyCode: 'INR',
        ),
        MockProductDetails(
          id: 'com.trimso.elite_spotlight_monthly',
          title: 'Elite Spotlight',
          description: 'Pulsing gold borders, Elite partner badge and 2.0x weight (top spot!)',
          price: '₹300/mo',
          rawPrice: 300.0,
          currencyCode: 'INR',
        ),
      ];
    }

    try {
      final bool available = await _iap.isAvailable();
      if (!available) return [];
      final ProductDetailsResponse response = await _iap.queryProductDetails(productIds);
      return response.productDetails;
    } catch (e) {
      debugPrint('[SubscriptionManager] loadProducts error: $e');
      return [];
    }
  }

  // Initiate purchase flow
  Future<void> subscribe(ProductDetails product, dynamic salonId, {required Function(bool success) onComplete}) async {
    _pendingSalonId = salonId;
    if (useMock) {
      // Trigger simulated verification after 1.5 seconds mock delay
      await Future.delayed(const Duration(milliseconds: 1500));
      final mockToken = 'mock_tx_${product.id.split('.').last}_${DateTime.now().millisecondsSinceEpoch}';
      
      final success = await _verifyWithBackend(
        purchaseToken: mockToken, 
        productId: product.id, 
        source: 'mock', 
        salonId: salonId,
      );
      onComplete(success);
      return;
    }

    try {
      final PurchaseParam purchaseParam = PurchaseParam(
        productDetails: product,
        applicationUserName: Supabase.instance.client.auth.currentUser?.id,
      );
      final initiated = await _iap.buyNonConsumable(purchaseParam: purchaseParam);
      if (!initiated) {
        onPurchaseFailed?.call("Could not initiate purchase.");
        onComplete(false);
      }
    } catch (e) {
      onPurchaseFailed?.call(e.toString());
      onComplete(false);
    }
  }

  Future<void> _onPurchaseUpdate(List<PurchaseDetails> purchaseDetailsList) async {
    for (var purchase in purchaseDetailsList) {
      if (purchase.status == PurchaseStatus.purchased || purchase.status == PurchaseStatus.restored) {
        final token = purchase.verificationData.serverVerificationData;
        final source = Platform.isAndroid ? 'google' : 'apple';
        final targetSalonId = _pendingSalonId;
        if (targetSalonId == null) {
          onPurchaseFailed?.call("Missing salon context for subscription verification.");
          continue;
        }
        
        final success = await _verifyWithBackend(
          purchaseToken: token,
          productId: purchase.productID,
          source: source,
          salonId: targetSalonId,
        );
        
        if (success && purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
      } else if (purchase.status == PurchaseStatus.canceled) {
        onPurchaseFailed?.call("Purchase cancelled");
      } else if (purchase.status == PurchaseStatus.error) {
        onPurchaseFailed?.call(purchase.error?.message ?? "Transaction failed");
      }
    }
  }

  Future<bool> _verifyWithBackend({
    required String purchaseToken,
    required String productId,
    required String source,
    required dynamic salonId,
  }) async {
    if (useMock) {
      try {
        final String tier = productId.contains('basic')
            ? 'basic'
            : productId.contains('premium')
                ? 'premium'
                : 'elite';
        
        final expiresAt = DateTime.now().add(const Duration(days: 30)).toUtc().toIso8601String();

        // 1. Direct update to barber_shops
        try {
          await Supabase.instance.client
              .from('barber_shops')
              .update({
                'promotion_tier': tier,
                'promotion_expires_at': expiresAt,
              })
              .eq('id', int.tryParse(salonId.toString()) ?? salonId);
        } catch (dbErr) {
          debugPrint("⚠️ barber_shops database update failed (possibly missing columns): $dbErr");
        }

        // 2. Direct log to owner_subscriptions
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          try {
            await Supabase.instance.client
                .from('owner_subscriptions')
                .insert({
                  'owner_id': user.id,
                  'salon_id': int.tryParse(salonId.toString()) ?? salonId,
                  'tier': tier,
                  'status': 'active',
                  'purchase_source': 'mock',
                  'purchase_token': purchaseToken,
                  'expires_at': expiresAt,
                });
          } catch (dbErr) {
            debugPrint("⚠️ owner_subscriptions insert failed/bypassed: $dbErr");
          }
        }

        onPurchaseSuccess?.call(tier);
        return true;
      } catch (e) {
        debugPrint("❌ Direct sandbox verification failed: $e");
        onPurchaseFailed?.call(e.toString());
        return false;
      }
    }

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'verify-subscription',
        body: {
          'purchaseToken': purchaseToken,
          'productId': productId,
          'source': source,
          'salonId': int.tryParse(salonId.toString()) ?? salonId,
        },
      );

      if (response.status == 200) {
        final tier = response.data['tier'] ?? 'basic';
        onPurchaseSuccess?.call(tier);
        return true;
      } else {
        final msg = response.data['message'] ?? 'Verification failed';
        onPurchaseFailed?.call(msg);
      }
    } catch (e) {
      debugPrint("❌ Verification failed: $e");
      onPurchaseFailed?.call(e.toString());
    }
    return false;
  }
}

class MockProductDetails implements ProductDetails {
  @override
  final String id;
  @override
  final String title;
  @override
  final String description;
  @override
  final String price;
  @override
  final double rawPrice;
  @override
  final String currencyCode;
  @override
  final String currencySymbol = '₹';

  MockProductDetails({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.rawPrice,
    required this.currencyCode,
  });
}
