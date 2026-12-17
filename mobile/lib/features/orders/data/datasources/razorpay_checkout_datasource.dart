import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

enum RazorpayOutcome { success, cancelled, failed }

/// Result of one Razorpay Checkout attempt.
class RazorpayCheckoutResult {
  final RazorpayOutcome outcome;
  final String? razorpayPaymentId;
  final String? razorpaySignature;
  final String? message;

  const RazorpayCheckoutResult._(
    this.outcome, {
    this.razorpayPaymentId,
    this.razorpaySignature,
    this.message,
  });

  factory RazorpayCheckoutResult.success({
    required String paymentId,
    required String signature,
  }) => RazorpayCheckoutResult._(
    RazorpayOutcome.success,
    razorpayPaymentId: paymentId,
    razorpaySignature: signature,
  );

  factory RazorpayCheckoutResult.cancelled() =>
      const RazorpayCheckoutResult._(RazorpayOutcome.cancelled);

  factory RazorpayCheckoutResult.failed(String message) =>
      RazorpayCheckoutResult._(RazorpayOutcome.failed, message: message);
}

/// Wraps razorpay_flutter's event-emitter Checkout in a single awaitable call.
class RazorpayCheckoutDataSource {
  Future<RazorpayCheckoutResult> open({
    required String keyId,
    required String razorpayOrderId,
    required int amountPaise,
    required String name,
    String? email,
    String? contact,
  }) {
    final razorpay = Razorpay();
    final completer = Completer<RazorpayCheckoutResult>();

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (
      PaymentSuccessResponse response,
    ) {
      if (!completer.isCompleted) {
        completer.complete(
          RazorpayCheckoutResult.success(
            paymentId: response.paymentId ?? '',
            signature: response.signature ?? '',
          ),
        );
      }
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (
      PaymentFailureResponse response,
    ) {
      if (completer.isCompleted) return;
      if (response.code == Razorpay.PAYMENT_CANCELLED) {
        completer.complete(RazorpayCheckoutResult.cancelled());
      } else {
        completer.complete(
          RazorpayCheckoutResult.failed(response.message ?? 'Payment failed.'),
        );
      }
    });
    // Razorpay settles wallet payments asynchronously outside the Checkout UI;
    // there's nothing more to wait for here, so treat it as "try again".
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (
      ExternalWalletResponse response,
    ) {
      if (!completer.isCompleted) {
        completer.complete(
          RazorpayCheckoutResult.failed(
            'Finish this payment in your wallet app, then retry.',
          ),
        );
      }
    });

    razorpay.open({
      'key': keyId,
      'order_id': razorpayOrderId,
      'amount': amountPaise,
      'name': 'Garuda',
      'prefill': {'name': name, 'contact': contact ?? '', 'email': email ?? ''},
    });

    return completer.future.whenComplete(razorpay.clear);
  }
}
