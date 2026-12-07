import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentException implements Exception {
  final String message;
  final bool isSlotConflict;
  final bool isRefunded;

  const PaymentException(
    this.message, {
    this.isSlotConflict = false,
    this.isRefunded = false,
  });

  @override
  String toString() => message;
}

class RazorpayOrderResult {
  final String orderId;
  final int amountPaise;
  final String currency;
<<<<<<< HEAD
  final bool freeBooking;
=======
>>>>>>> ae3954f (Save local Trimso changes)

  const RazorpayOrderResult({
    required this.orderId,
    required this.amountPaise,
    required this.currency,
<<<<<<< HEAD
    this.freeBooking = false,
=======
>>>>>>> ae3954f (Save local Trimso changes)
  });
}

class PaymentVerificationResult {
  final int bookingId;
  final String paymentId;
  final String paymentStatus;

  const PaymentVerificationResult({
    required this.bookingId,
    required this.paymentId,
    required this.paymentStatus,
  });
}

class PaymentService {
  late final Razorpay _razorpay;
  late final String _razorpayKey;

  PaymentService({
    required void Function(PaymentSuccessResponse) onSuccess,
    required void Function(PaymentFailureResponse) onError,
    required void Function(ExternalWalletResponse) onExternalWallet,
  }) {
    _razorpayKey = (dotenv.env['RAZORPAY_KEY'] ?? '').trim();
    if (_razorpayKey.isEmpty) {
      debugPrint(
          '⚠️ RAZORPAY_KEY is missing from .env — online payments will be disabled.');
    }

    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, onError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, onExternalWallet);
  }

  bool get isConfigured => _razorpayKey.isNotEmpty;

  bool get isTestMode => _razorpayKey.startsWith('rzp_test_');

  void dispose() {
    _razorpay.clear();
  }

  static Map<String, dynamic>? _decodeMap(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  Future<RazorpayOrderResult> createOrder({
<<<<<<< HEAD
    required double platformChargeRupees,
=======
    required double amountRupees,
>>>>>>> ae3954f (Save local Trimso changes)
    required dynamic salonId,
    required List<dynamic> serviceIds,
    String? couponCode,
    required Map<String, String> notes,
  }) async {
    if (!isConfigured) {
      throw const PaymentException(
        'Online payment is temporarily unavailable. Please select Pay at Salon.',
      );
    }

<<<<<<< HEAD
    final int clientAmountPaise = (platformChargeRupees * 100).round();
=======
    final int clientAmountPaise = (amountRupees * 100).round();
    if (clientAmountPaise < 100) {
      throw const PaymentException(
        'Minimum online payment amount is ₹1.00.',
      );
    }
>>>>>>> ae3954f (Save local Trimso changes)

    try {
      final res = await Supabase.instance.client.functions.invoke(
        'razorpay-create-order',
        body: {
          'amount': clientAmountPaise,
          'currency': 'INR',
          'receipt': 'rcpt_${DateTime.now().millisecondsSinceEpoch}',
          'salon_id': salonId,
          'service_ids': serviceIds,
          if (couponCode != null && couponCode.isNotEmpty)
            'coupon_code': couponCode,
          'notes': notes,
        },
      );

      final data = _decodeMap(res.data);
      if (data == null || data['success'] != true) {
        final errMsg = data?['error']?.toString() ??
            'Unable to initialize payment order. Please try again.';
        throw PaymentException(errMsg);
      }

<<<<<<< HEAD
      final bool isFreeBooking = data['free_booking'] == true ||
          ((data['amount'] as num?)?.toInt() ?? clientAmountPaise) == 0;
      final orderId = (data['order_id'] ?? '').toString().trim();
      if (!isFreeBooking && orderId.isEmpty) {
=======
      final orderId = (data['order_id'] ?? '').toString().trim();
      if (orderId.isEmpty) {
>>>>>>> ae3954f (Save local Trimso changes)
        throw const PaymentException(
          'Payment order ID missing from server response.',
        );
      }

      final serverAmount =
          (data['amount'] as num?)?.toInt() ?? clientAmountPaise;
      final currency = (data['currency'] ?? 'INR').toString();

      return RazorpayOrderResult(
        orderId: orderId,
        amountPaise: serverAmount,
        currency: currency,
<<<<<<< HEAD
        freeBooking: isFreeBooking,
=======
>>>>>>> ae3954f (Save local Trimso changes)
      );
    } on PaymentException {
      rethrow;
    } on FunctionException catch (e) {
      final errMap = _decodeMap(e.details);
      final msg = errMap?['error']?.toString() ??
          e.reasonPhrase ??
          'Unable to create payment order.';
      throw PaymentException(msg);
    } catch (e) {
      throw PaymentException('Failed to create payment order: $e');
    }
  }

  void openCheckout({
    required RazorpayOrderResult order,
    required String merchantName,
    required String description,
    String? userPhone,
    String? userEmail,
    Map<String, String>? notes,
  }) {
    if (!isConfigured) {
      throw const PaymentException('Razorpay key is not configured.');
    }
    if (order.orderId.isEmpty) {
      throw const PaymentException('Cannot open checkout without an order ID.');
    }

    final Map<String, String> prefill = {};
    final phone = (userPhone ?? '').trim();
    final email = (userEmail ?? '').trim();
    if (phone.isNotEmpty) prefill['contact'] = phone;
    if (email.isNotEmpty) prefill['email'] = email;

    final options = <String, dynamic>{
      'key': _razorpayKey,
      'amount': order.amountPaise,
      'currency': order.currency,
      'order_id': order.orderId,
      'name': merchantName,
      'description': description,
      'retry': {'enabled': true, 'max_count': 1},
      'send_sms_hash': true,
      if (prefill.isNotEmpty) 'prefill': prefill,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    };

    _razorpay.open(options);
  }

  Future<PaymentVerificationResult> verifyPaymentAndBook({
    required String paymentId,
    required String orderId,
    required String signature,
    required String idempotencyKey,
    required String userId,
    required dynamic salonId,
    required String serviceName,
    required double price,
<<<<<<< HEAD
    required double serviceAmount,
    required double couponDiscount,
    required double amountPayableToSalon,
    required double platformBookingCharge,
    required double totalBookingAmount,
    String? platformChargeCity,
    int? platformChargeConfigId,
=======
>>>>>>> ae3954f (Save local Trimso changes)
    required DateTime bookingDate,
    required DateTime endTime,
    dynamic staffId,
  }) async {
    if (paymentId.isEmpty || orderId.isEmpty || signature.isEmpty) {
      throw const PaymentException(
        'Incomplete payment response received. If money was debited, it will be refunded automatically.',
      );
    }

    try {
      final res = await Supabase.instance.client.functions.invoke(
        'razorpay-verify-payment',
        body: {
          'razorpay_order_id': orderId,
          'razorpay_payment_id': paymentId,
          'razorpay_signature': signature,
          'idempotency_key': idempotencyKey,
          'user_id': userId,
          'salon_id': salonId,
          'service_name': serviceName,
          'price': price,
<<<<<<< HEAD
          'service_amount': serviceAmount,
          'coupon_discount': couponDiscount,
          'amount_payable_to_salon': amountPayableToSalon,
          'platform_booking_charge': platformBookingCharge,
          'total_booking_amount': totalBookingAmount,
          'platform_charge_city': platformChargeCity,
          'platform_charge_config_id': platformChargeConfigId,
=======
>>>>>>> ae3954f (Save local Trimso changes)
          'booking_date': bookingDate.toUtc().toIso8601String(),
          'end_time': endTime.toUtc().toIso8601String(),
          'staff_id': staffId,
        },
      );

      final data = _decodeMap(res.data);
      if (data == null || data['success'] != true) {
        throw PaymentException(
          data?['error']?.toString() ??
              'Payment verification failed. Please contact support with Payment ID: $paymentId',
          isSlotConflict: data?['slot_conflict'] == true,
          isRefunded: data?['refunded'] == true,
        );
      }

      final bookingId = (data['booking_id'] as num?)?.toInt();
      if (bookingId == null) {
        throw const PaymentException(
          'Booking reference missing after verification.',
        );
      }

      return PaymentVerificationResult(
        bookingId: bookingId,
        paymentId: (data['payment_id'] ?? paymentId).toString(),
        paymentStatus: (data['payment_status'] ?? 'paid').toString(),
      );
    } on PaymentException {
      rethrow;
    } on FunctionException catch (e) {
      final errMap = _decodeMap(e.details);
      final isSlotConflict = errMap?['slot_conflict'] == true;
      final isRefunded = errMap?['refunded'] == true;
      final msg = errMap?['error']?.toString() ??
          e.reasonPhrase ??
          'Payment verification failed. Reference: $paymentId';
      throw PaymentException(
        msg,
        isSlotConflict: isSlotConflict,
        isRefunded: isRefunded,
      );
    } catch (e) {
      throw PaymentException(
        'Unable to verify payment ($e). Reference: $paymentId',
      );
    }
  }
}
