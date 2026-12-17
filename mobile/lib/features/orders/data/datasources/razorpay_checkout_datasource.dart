import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

enum RazorpayOutcome { success, cancelled, failed }

class RazorpayCheckoutResult {
  final RazorpayOutcome outcome;
  final String? paymentId;
  final String? razorpayOrderId;
  final String? signature;
  final String? message;

  const RazorpayCheckoutResult._(
    this.outcome, {
    this.paymentId,
    this.razorpayOrderId,
    this.signature,
    this.message,
  });

  const RazorpayCheckoutResult.success({
    required String paymentId,
    required String razorpayOrderId,
    required String signature,
  }) : this._(
         RazorpayOutcome.success,
         paymentId: paymentId,
         razorpayOrderId: razorpayOrderId,
         signature: signature,
       );

  const RazorpayCheckoutResult.cancelled() : this._(RazorpayOutcome.cancelled);

  const RazorpayCheckoutResult.failed(String message)
    : this._(RazorpayOutcome.failed, message: message);
}

/// Wraps razorpay_flutter's event-emitter API (`on`/`open`) in a single awaitable call.
/// The SDK has no per-call handle, only global listeners, so this creates and clears one
/// [Razorpay] instance per checkout attempt.
class RazorpayCheckoutDataSource {
  Future<RazorpayCheckoutResult> open({
    required String keyId,
    required String razorpayOrderId,
    required int amountPaise,
    required String name,
    String? email,
    required String contact,
  }) {
    final completer = Completer<RazorpayCheckoutResult>();
    final razorpay = Razorpay();

    void finish(RazorpayCheckoutResult result) {
      if (!completer.isCompleted) completer.complete(result);
      razorpay.clear();
    }

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      finish(
        RazorpayCheckoutResult.success(
          paymentId: r.paymentId!,
          razorpayOrderId: r.orderId!,
          signature: r.signature!,
        ),
      );
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      finish(
        r.code == Razorpay.PAYMENT_CANCELLED
            ? const RazorpayCheckoutResult.cancelled()
            : RazorpayCheckoutResult.failed(
                r.message ?? 'Payment failed. Please try again.',
              ),
      );
    });
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {
      // Razorpay settles an external wallet choice asynchronously outside this screen;
      // from the app's side that reads the same as "not paid yet, try again".
      finish(
        const RazorpayCheckoutResult.failed(
          'Complete the payment in your wallet app, then retry.',
        ),
      );
    });

    razorpay.open({
      'key': keyId,
      'order_id': razorpayOrderId,
      'amount': amountPaise,
      'currency': 'INR',
      'name': 'Garuda',
      'prefill': {
        'name': name,
        'contact': contact,
        if (email != null && email.isNotEmpty) 'email': email,
      },
    });
    return completer.future;
  }
}
